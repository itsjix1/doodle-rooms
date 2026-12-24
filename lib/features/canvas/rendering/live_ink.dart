import 'dart:math' as math;
import 'dart:ui';

import '../application/canvas_controller.dart' show ActiveStroke;
import '../domain/stroke.dart';
import '../domain/stroke_brush.dart';
import '../domain/stroke_points.dart';
import 'brush_geometry.dart';
import 'brush_line.dart';
import 'brush_marks.dart';
import 'brush_stamps.dart';
import 'ink_frame.dart';
import 'stroke_geometry.dart';
import 'stroke_painting.dart';

/// A stroke that is still being drawn, here or by another member.
///
/// The brushes that follow their line keep the part that no longer changes in
/// an image and add to it, so that a frame costs the same however long the
/// stroke is.
abstract class LiveInk {
  factory LiveInk(ActiveStroke stroke, Size canvas) {
    if (stroke.shape) return _LiveShape();
    final brush = stroke.tool == StrokeTool.pen
        ? StrokeBrush.byId(stroke.brush)
        : null;
    if (brush == null || brush == StrokeBrush.stars) {
      return _LivePath(stars: brush == StrokeBrush.stars);
    }
    final stamps = StampBrush.of(brush);
    if (stamps == null) {
      return _LiveDip(stroke, canvas, soft: brush == StrokeBrush.dipSoft);
    }
    final image = BrushStamps.of(stamps.stamp);
    // A plain line rather than none.
    return image == null
        ? _LivePath(stars: false)
        : _LiveStamps(stroke, canvas, stamps, image);
  }

  /// Paints [stroke], which may have got more points since the last time, on a
  /// canvas in logical units whose pixels are those of [frame].
  void paint(Canvas canvas, ActiveStroke stroke, InkFrame frame);

  void dispose();
}

/// A shape. It has few points, and all of them can change with every movement.
class _LiveShape implements LiveInk {
  @override
  void paint(Canvas canvas, ActiveStroke stroke, InkFrame frame) =>
      canvas.drawPath(
        shapePath(stroke.points),
        shapePaint(stroke.tool, stroke.color, stroke.width),
      );

  @override
  void dispose() {}
}

/// A stroke that is one path.
///
/// Only its last stretch is outlined again whenever there are more points: the
/// stretches before are kept, and overlap a little. As they are in one path,
/// that does not show, not even with ink one can see through.
class _LivePath implements LiveInk {
  _LivePath({required this.stars});

  /// Points of a stretch.
  static const int _stretch = 300;

  final bool stars;
  int _values = -1;
  late Path _path;
  GrowingStars? _stars;

  /// The outline of the first points, up to number [_keptPoints].
  final Path _kept = Path();
  int _keptPoints = 0;

  @override
  void paint(Canvas canvas, ActiveStroke stroke, InkFrame frame) {
    if (_values != stroke.points.length) {
      _values = stroke.points.length;
      _path = stars
          ? (_stars ??= GrowingStars(stroke.width)).of(stroke.points)
          : _outline(stroke.points, stroke.width);
    }
    canvas.drawPath(_path, strokePaint(stroke.tool, stroke.color));
  }

  Path _outline(List<double> points, double width) {
    while (points.length ~/ 2 - _keptPoints > _stretch * 2) {
      final end = _keptPoints + _stretch;
      _kept.addPath(_part(points, width, end), Offset.zero);
      _keptPoints = end;
    }
    final rest = _part(points, width, points.length ~/ 2);
    if (_keptPoints == 0) return rest;
    return Path.from(_kept)..addPath(rest, Offset.zero);
  }

  /// The outline from a little before [_keptPoints] up to point [end].
  Path _part(List<double> points, double width, int end) {
    var from = _keptPoints;
    var overlap = 0.0;
    while (from > 0 && overlap < width * 3) {
      from--;
      overlap += math.sqrt(
        math.pow(points[from * 2] - points[from * 2 + 2], 2) +
            math.pow(points[from * 2 + 1] - points[from * 2 + 3], 2),
      );
    }
    return strokeOutlinePath(
      points.sublist(from * 2, end * 2),
      width,
      complete: false,
    );
  }

  @override
  void dispose() {}
}

/// The stroke with as many marks as a line of its length has. When it has got
/// so long that it needs fewer, another trace takes over.
abstract class _Trace {
  _Trace(this.thinning, double step) : line = BrushLine(step * thinning.stride);

  final BrushThinning thinning;
  final BrushLine line;

  /// The first [painted] marks or stamps, which no longer change.
  Image? image;
  int painted = 0;

  /// True from when the thin start no longer depends on the length.
  bool _settled = false;

  void update(BrushPoints points, double reach) {
    line.update(points.fixed, points.tail);
    _settled =
        _settled ||
        (line.length * 0.45 >= reach && line.fixedCount >= StampBrush.fewest);
    trace();
  }

  /// Called when [line] has changed.
  void trace() {}

  /// How many marks or stamps no longer change.
  int get settled;

  void forget() {
    image?.dispose();
    image = null;
    painted = 0;
  }
}

abstract class _LiveBrush<T extends _Trace> implements LiveInk {
  _LiveBrush(ActiveStroke stroke, Size canvas)
    : width = stroke.width,
      color = stroke.color,
      _points = BrushPoints(canvas: canvas);

  final double width;
  final Color color;
  final BrushPoints _points;
  int _revision = 0;
  int _values = -1;
  InkFrame? _frame;

  T? _trace;

  /// The one that takes over as soon as it has caught up.
  T? _next;

  /// Length of the thin start.
  double get reach;
  BrushThinning thinningOf(double length);
  T traceOf(BrushThinning thinning);

  /// Adds to the image of [trace] what is settled, for about [pixels].
  void settle(T trace, InkFrame frame, double pixels);
  void paintTrace(Canvas canvas, T trace, InkFrame frame);

  @override
  void paint(Canvas canvas, ActiveStroke stroke, InkFrame frame) {
    if (_values != stroke.points.length) {
      _values = stroke.points.length;
      _points.update(stroke.points);
      if (_revision != _points.revision) {
        _revision = _points.revision;
        _forget();
      }
      _follow();
    }
    if (_frame != frame) {
      _frame = frame;
      _trace?.forget();
      _next?.forget();
    }
    if (_next case final next?) {
      settle(next, frame, InkBudget.framePixels);
      if (next.painted >= next.settled || next.image == null) {
        _trace?.forget();
        _trace = next;
        _next = null;
      }
    }
    final trace = _trace!;
    settle(trace, frame, double.infinity);
    paintTrace(canvas, trace, frame);
  }

  void _follow() {
    var trace = _trace;
    if (trace == null) {
      trace = _trace = traceOf(const BrushThinning(0))..update(_points, reach);
      final thinning = thinningOf(trace.line.length);
      if (thinning.level > 0) {
        trace = _trace = traceOf(thinning)..update(_points, reach);
      }
      return;
    }
    trace.update(_points, reach);
    _next?.update(_points, reach);
    final thinning = thinningOf(trace.line.length);
    if (thinning.level > (_next ?? trace).thinning.level) {
      _next?.forget();
      _next = traceOf(thinning)..update(_points, reach);
    }
  }

  void _forget() {
    _trace?.forget();
    _next?.forget();
    _trace = _next = null;
  }

  @override
  void dispose() => _forget();
}

class _StampTrace extends _Trace {
  _StampTrace(super.thinning, super.step, this.trail);

  final StampTrail trail;

  /// Marks of the line whose stamps no longer change.
  int _marks = 0;

  @override
  int settled = 0;

  @override
  void trace() {
    trail.shorten(settled);
    if (_settled) {
      trail.add(line, thinning, _marks, line.fixedCount, complete: false);
      _marks = line.fixedCount;
      settled = trail.count;
    }
    trail.add(line, thinning, _marks, line.count, complete: false);
  }
}

class _LiveStamps extends _LiveBrush<_StampTrace> {
  _LiveStamps(super.stroke, super.canvas, this.brush, this.stamp)
    : _seed = _seedOf(stroke, canvas);

  /// That of the finished stroke, whose points stay near the canvas.
  static int _seedOf(ActiveStroke stroke, Size canvas) {
    final first = BrushPoints.prepare(
      stroke.points.sublist(0, 2),
      canvas: canvas,
    );
    return BrushRandom.seedOf(first[0], first[1]);
  }

  final StampBrush brush;
  final Image stamp;
  final int _seed;

  @override
  double get reach => width * brush.reach;

  @override
  BrushThinning thinningOf(double length) =>
      BrushThinning.of(length, brush.stepOf(width), StampBrush.most);

  @override
  _StampTrace traceOf(BrushThinning thinning) => _StampTrace(
    thinning,
    brush.stepOf(width),
    StampTrail(
      brush: brush,
      image: stamp,
      width: width,
      color: color,
      seed: _seed,
    ),
  );

  @override
  void settle(_StampTrace trace, InkFrame frame, double pixels) {
    final each = math.pow(width * brush.size * frame.scale, 2) + 200;
    final waiting = trace.settled - trace.painted;
    // A few are painted faster than an image.
    if (waiting < 256 && waiting * each < InkBudget.framePixels / 4) return;
    final before = trace.image;
    trace.image = frame.image(before, (canvas) {
      trace.painted = trace.trail
          .paint(
            canvas,
            trace.painted,
            trace.settled,
            region: frame.region,
            most: pixels.isFinite ? math.max(1, pixels ~/ each) : null,
          )
          .next;
    });
    before?.dispose();
  }

  @override
  void paintTrace(Canvas canvas, _StampTrace trace, InkFrame frame) {
    if (trace.image case final image?) {
      frame.draw(canvas, image, frame.region);
    }
    trace.trail.paint(
      canvas,
      trace.painted,
      trace.trail.count,
      region: frame.region,
    );
  }
}

class _DipTrace extends _Trace {
  _DipTrace(super.thinning, super.step);

  /// [image] with soft edges.
  Image? softImage;

  /// The last mark whose neighbours no longer move. The outline is cut there,
  /// so it is both the end of the image and the start of the rest.
  @override
  int get settled => _settled ? line.fixedCount - 2 : 0;

  @override
  void forget() {
    super.forget();
    softImage?.dispose();
    softImage = null;
  }
}

class _LiveDip extends _LiveBrush<_DipTrace> {
  _LiveDip(super.stroke, super.canvas, {required bool soft})
    : _blur = soft ? DipPen.blurOf(stroke.width) : 0;

  /// How soft the edges are; 0 for hard ones.
  final double _blur;

  bool get _isSoft => _blur > 0;

  static const Color _white = Color(0xFFFFFFFF);

  @override
  double get reach => width * DipPen.reach;

  @override
  BrushThinning thinningOf(double length) => DipPen.thinningOf(length, width);

  @override
  _DipTrace traceOf(BrushThinning thinning) =>
      _DipTrace(thinning, DipPen.stepOf(width));

  /// The image is always made of a single outline: again from the start, but
  /// only each time the line has got a quarter longer.
  @override
  void settle(_DipTrace trace, InkFrame frame, double pixels) {
    final waiting = trace.settled - trace.painted;
    if (waiting < math.max(256, trace.painted ~/ 4)) return;
    trace.forget();
    final outline = DipPen.outline(
      trace.line,
      width,
      complete: false,
      to: trace.settled,
    );
    Image image({required bool soft}) => frame.image(
      null,
      (canvas) => canvas.drawPath(outline, dipPaint(_white, width, soft: soft)),
    );
    trace
      ..image = image(soft: false)
      ..softImage = _isSoft ? image(soft: true) : null
      ..painted = trace.settled;
  }

  @override
  void paintTrace(Canvas canvas, _DipTrace trace, InkFrame frame) {
    final image = trace.image;
    if (image == null) {
      final paint = dipPaint(color, width, soft: _isSoft);
      canvas.drawPath(
        DipPen.outline(trace.line, width, complete: false),
        paint,
      );
      if (DipPen.drop(trace.line, width) case final drop?) {
        canvas.drawPath(drop, paint);
      }
      return;
    }
    // Overlapping a little, or the cut would show as a hairline.
    final rest = DipPen.outline(
      trace.line,
      width,
      complete: false,
      from: math.max(0, trace.painted - 2),
    );
    // The images are white and get their colour here.
    final tint = Paint()
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    void paintHard() {
      frame.draw(canvas, image, frame.region, tint);
      canvas.drawPath(rest, dipPaint(color, width, soft: false));
    }

    final softImage = trace.softImage;
    if (softImage == null) {
      paintHard();
      return;
    }
    // Where the rest is, it is joined to the image before the edges get soft.
    // Two soft edges on top of each other would be too dark.
    final around = rest.getBounds().inflate(_blur * 3);
    canvas
      ..save()
      ..clipRect(around, clipOp: ClipOp.difference, doAntiAlias: false);
    frame.draw(canvas, softImage, frame.region, tint);
    canvas
      ..restore()
      ..save()
      ..clipRect(around, doAntiAlias: false)
      ..saveLayer(
        around.inflate(_blur * 3),
        Paint()..imageFilter = ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
      );
    paintHard();
    canvas
      ..restore()
      ..restore();
  }
}
