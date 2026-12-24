import 'dart:math' as math;
import 'dart:ui';

import '../domain/stroke.dart';
import '../domain/stroke_brush.dart';
import 'brush_geometry.dart';
import 'brush_line.dart';
import 'brush_marks.dart';
import 'brush_stamps.dart';
import 'stroke_geometry.dart';

/// Paints a finished stroke in logical units, whatever its tool and brush.
///
/// Every place that shows strokes paints them with this or, a list of them or
/// a part of one, with [paintStrokes].
void paintStroke(Canvas canvas, Stroke stroke) =>
    StrokeInk(stroke).paint(canvas);

/// Whether [stroke] is made of stamps, and a plain line as long as there are
/// none (see [BrushStamps]).
bool needsStamps(Stroke stroke) =>
    StampBrush.of(StrokeBrush.byId(stroke.brush)) != null;

/// Where [stroke] can leave ink.
Rect strokeBounds(Stroke stroke) {
  final points = stroke.points;
  var left = points[0];
  var top = points[1];
  var right = left;
  var bottom = top;
  for (var i = 2; i < points.length; i += 2) {
    left = math.min(left, points[i]);
    right = math.max(right, points[i]);
    top = math.min(top, points[i + 1]);
    bottom = math.max(bottom, points[i + 1]);
  }
  // The widest is the airbrush, 0.89 of its width to each side.
  return Rect.fromLTRB(left, top, right, bottom).inflate(stroke.width + 1);
}

/// About how much work it is to paint [strokes] at [scale] pixels per logical
/// unit, in filled pixels. Much faster than to prepare them.
double estimateInk(Iterable<Stroke> strokes, double scale) {
  var pixels = 0.0;
  for (final stroke in strokes) {
    final brush = StrokeBrush.byId(stroke.brush);
    final stamps = StampBrush.of(brush);
    if (stamps != null) {
      var length = 0.0;
      for (var i = 1; i < stroke.pointCount; i++) {
        length += (stroke.pointAt(i) - stroke.pointAt(i - 1)).distance;
      }
      final count = math.min(
        length / stamps.stepOf(stroke.width) + StampBrush.fewest,
        StampBrush.most,
      );
      pixels += count * _stampPixels(stamps, stroke.width, scale);
    } else {
      pixels += _pathPixels;
      if (brush == StrokeBrush.dipSoft) {
        pixels += _blurredPixels(strokeBounds(stroke), scale);
      }
    }
  }
  return pixels;
}

/// What a path costs apart from its size, in filled pixels.
const double _pathPixels = 20000;

double _stampPixels(StampBrush brush, double width, double scale) =>
    math.pow(width * brush.size * scale, 2) + 200;

double _blurredPixels(Rect bounds, double scale) =>
    3 * bounds.width * bounds.height * scale * scale;

/// A finished stroke, ready to be painted any number of times.
sealed class StrokeInk {
  factory StrokeInk(Stroke stroke) {
    // A single point is a dot, as always.
    if (stroke.shape && stroke.pointCount > 1) return _PathInk.shape(stroke);
    final brush = StrokeBrush.byId(stroke.brush);
    switch (brush) {
      case StrokeBrush.pencil || StrokeBrush.spray:
        final stamps = StampBrush.of(brush)!;
        final image = BrushStamps.of(stamps.stamp);
        // A plain line rather than none.
        if (image == null) return _PathInk.plain(stroke);
        return _StampInk(stroke, stamps, image);
      case StrokeBrush.dip || StrokeBrush.dipSoft:
        return _PathInk.dip(stroke, soft: brush == StrokeBrush.dipSoft);
      case StrokeBrush.stars:
        return _PathInk([
          starsPath(stroke.points, stroke.width),
        ], strokePaint(stroke.tool, stroke.color));
      case null:
        return _PathInk.plain(stroke);
    }
  }

  /// Whether it is worth keeping for the next time: made with some work, and
  /// small.
  bool get isKept;

  /// Paints all of it; only what touches [region], if given.
  void paint(Canvas canvas, {Rect? region});

  /// Paints from [part] on for about [pixels] filled pixels at [scale].
  /// Returns the part to go on with, null when it is done, and the pixels.
  ({int? next, double pixels}) paintSome(
    Canvas canvas, {
    required int part,
    required double scale,
    required double pixels,
    Rect? region,
  });
}

/// One or more filled outlines, or the line of a shape.
final class _PathInk implements StrokeInk {
  _PathInk(this.paths, this.paintWith, {this.isBlurred = false});

  factory _PathInk.plain(Stroke stroke) => _PathInk([
    strokeOutlinePath(stroke.points, stroke.width),
  ], strokePaint(stroke.tool, stroke.color));

  factory _PathInk.shape(Stroke stroke) => _PathInk([
    shapePath(stroke.points),
  ], shapePaint(stroke.tool, stroke.color, stroke.width));

  factory _PathInk.dip(Stroke stroke, {required bool soft}) {
    final width = stroke.width;
    final thinning = DipPen.thinningOf(
      BrushLine.lengthOf(stroke.points),
      width,
    );
    final line = BrushLine(DipPen.stepOf(width) * thinning.stride)
      ..update(stroke.points);
    return _PathInk(
      [DipPen.outline(line, width, complete: true), ?DipPen.drop(line, width)],
      dipPaint(stroke.color, width, soft: soft),
      isBlurred: soft,
    );
  }

  final List<Path> paths;
  final Paint paintWith;
  final bool isBlurred;

  @override
  bool get isKept => true;

  @override
  void paint(Canvas canvas, {Rect? region}) {
    for (final path in paths) {
      canvas.drawPath(path, paintWith);
    }
  }

  @override
  ({int? next, double pixels}) paintSome(
    Canvas canvas, {
    required int part,
    required double scale,
    required double pixels,
    Rect? region,
  }) {
    paint(canvas);
    var spent = _pathPixels;
    if (isBlurred) {
      final bounds = paths.first.getBounds();
      final shown = region == null ? bounds : bounds.intersect(region);
      if (!shown.isEmpty) spent += _blurredPixels(shown, scale);
    }
    return (next: null, pixels: spent);
  }
}

final class _StampInk implements StrokeInk {
  _StampInk(Stroke stroke, StampBrush brush, Image image)
    : trail = StampTrail(
        brush: brush,
        image: image,
        width: stroke.width,
        color: stroke.color,
        seed: BrushRandom.seedOf(stroke.points[0], stroke.points[1]),
      ) {
    final step = brush.stepOf(stroke.width);
    final thinning = BrushThinning.of(
      BrushLine.lengthOf(stroke.points),
      step,
      StampBrush.most,
    );
    final line = BrushLine(step * thinning.stride)..update(stroke.points);
    trail.add(line, thinning, 0, line.count, complete: true);
  }

  final StampTrail trail;

  // 40 bytes a stamp, and quickly made again.
  @override
  bool get isKept => false;

  @override
  void paint(Canvas canvas, {Rect? region}) =>
      trail.paint(canvas, 0, trail.count, region: region);

  @override
  ({int? next, double pixels}) paintSome(
    Canvas canvas, {
    required int part,
    required double scale,
    required double pixels,
    Rect? region,
  }) {
    final each = _stampPixels(trail.brush, trail.width, scale);
    final (:next, :painted) = trail.paint(
      canvas,
      part,
      trail.count,
      region: region,
      most: math.max(1, pixels.isFinite ? pixels ~/ each : trail.count),
    );
    return (next: next < trail.count ? next : null, pixels: painted * each);
  }
}

/// Paint for the outline of a dip pen.
Paint dipPaint(Color color, double width, {required bool soft}) {
  final paint = strokePaint(StrokeTool.pen, color);
  if (soft) {
    paint.maskFilter = MaskFilter.blur(BlurStyle.normal, DipPen.blurOf(width));
  }
  return paint;
}

/// How much may be painted at once so that frames still come in time.
class InkBudget {
  InkBudget({
    this.pixels = framePixels,
    this.time = const Duration(milliseconds: 5),
  });

  /// Everything there is.
  InkBudget.unlimited()
    : pixels = double.infinity,
      time = const Duration(days: 1);

  /// Filled pixels for one frame of a mid-range phone: a third of what it
  /// blends in 16 ms.
  static const double framePixels = 8e6;

  /// Pixels left.
  double pixels;

  /// For preparing the strokes, which the pixels say nothing about.
  final Duration time;

  final Stopwatch _clock = Stopwatch()..start();

  bool get isSpent => pixels <= 0 || _clock.elapsed >= time;
}

/// A place in a list of strokes that is painted in several goes.
class InkCursor {
  InkCursor([this.stroke = 0]);

  int stroke;

  /// How far [stroke] is painted already.
  int part = 0;

  StrokeInk? _ink;
}

/// Paints [strokes] from [cursor] on, moving it, until all are done or
/// [budget] is spent. Only a stroke too large for a budget of its own is left
/// half painted. Returns how many strokes it finished; those that do not touch
/// [region] are passed over but count.
int paintStrokes(
  Canvas canvas,
  List<Stroke> strokes,
  InkCursor cursor, {
  required double scale,
  required InkBudget budget,
  Rect? region,
  StrokeInk Function(Stroke stroke) inkOf = StrokeInk.new,
}) {
  final first = cursor.stroke;
  var painted = false;
  while (cursor.stroke < strokes.length) {
    if (painted && budget.isSpent) break;
    final stroke = strokes[cursor.stroke];
    final bounds = strokeBounds(stroke);
    if (region == null || bounds.overlaps(region)) {
      // One that no longer fits gets a budget of its own.
      if (painted && budget.pixels.isFinite && cursor.part == 0) {
        final shown = region == null ? bounds : bounds.intersect(region);
        final share =
            shown.width * shown.height / (bounds.width * bounds.height);
        if (estimateInk([stroke], scale) * share > budget.pixels) break;
      }
      final ink = cursor._ink ??= inkOf(stroke);
      final (:next, :pixels) = ink.paintSome(
        canvas,
        part: cursor.part,
        scale: scale,
        pixels: budget.pixels,
        region: region,
      );
      budget.pixels -= pixels;
      painted = true;
      if (next != null) {
        cursor.part = next;
        break;
      }
    }
    cursor
      ..stroke += 1
      ..part = 0
      .._ink = null;
  }
  return cursor.stroke - first;
}
