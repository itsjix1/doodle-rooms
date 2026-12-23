import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../domain/stroke_brush.dart';
import 'brush_line.dart';
import 'brush_stamps.dart';

/// Numbers of a brush that repeats a stamp along the line, as parts of its
/// width unless said otherwise.
enum StampBrush {
  spray(
    stamp: BrushStamp.spray,
    size: 1.7,
    step: 0.1,
    opacity: 0.6,
    jitter: 0.04,
    reach: 0,
  ),
  pencil(
    stamp: BrushStamp.pencil,
    size: 1.15,
    step: 0.09,
    opacity: 0.6,
    jitter: 0.07,
    reach: 5,
  );

  const StampBrush({
    required this.stamp,
    required this.size,
    required this.step,
    required this.opacity,
    required this.jitter,
    required this.reach,
  });

  final BrushStamp stamp;

  /// Diameter of a stamp.
  final double size;

  /// Distance between two stamps.
  final double step;

  /// Of one stamp, from 0 to 1.
  final double opacity;

  /// How far a stamp may be off the line.
  final double jitter;

  /// How long the thin ends are.
  final double reach;

  static StampBrush? of(StrokeBrush? brush) => switch (brush) {
    StrokeBrush.spray => spray,
    StrokeBrush.pencil => pencil,
    _ => null,
  };

  /// Most stamps of one stroke, so that no stroke of another member can be
  /// slow to draw. A longer line has fewer of them, see [BrushThinning].
  static const int most = 3000;

  /// Fewest stamps of one stroke: those of a dot.
  static const int fewest = 8;

  double stepOf(double width) => math.max(0.5, width * step);
}

/// The stamps of one stroke, ready to be painted in one go or in parts.
class StampTrail {
  StampTrail({
    required this.brush,
    required this.image,
    required this.width,
    required Color color,
    required this.seed,
  }) : _rgb = color.toARGB32() & 0xFFFFFF;

  final StampBrush brush;
  final Image image;
  final double width;
  final int seed;
  final int _rgb;

  /// Four numbers for each stamp, as [Canvas.drawRawAtlas] wants them.
  Float32List _transforms = Float32List(4 * 64);
  Int32List _colors = Int32List(64);

  /// Centers of the stamps.
  Float32List _centers = Float32List(2 * 64);

  int get count => _count;
  int _count = 0;

  /// Keeps the first [count] stamps only.
  void shorten(int count) => _count = math.min(count, _count);

  /// Adds the stamps for the marks of [line] in [from]..<[to].
  void add(
    BrushLine line,
    BrushThinning thinning,
    int from,
    int to, {
    required bool complete,
  }) {
    final length = line.length;
    final dotness = brushDotness(length, width);
    for (var mark = from; mark < to; mark++) {
      if (!thinning.keeps(mark)) continue;
      final full = math.max(
        dotness,
        brushTaper(
          line.at(mark),
          length,
          width * brush.reach,
          complete: complete,
        ),
      );
      _stamp(line.x(mark), line.y(mark), mark * thinning.stride, full);
    }
    // A dot is several stamps on one place; so is a line hardly longer.
    if (to == line.count) {
      for (var mark = to; mark < StampBrush.fewest; mark++) {
        _stamp(line.x(mark % to), line.y(mark % to), mark, 1);
      }
    }
  }

  void _stamp(double x, double y, int index, double full) {
    if (_count == _colors.length) _grow();
    final turn = BrushRandom.at(seed, index * 3) * math.pi * 2;
    final off = 2 * brush.jitter * width;
    final cx = x + (BrushRandom.at(seed, index * 3 + 1) - 0.5) * off;
    final cy = y + (BrushRandom.at(seed, index * 3 + 2) - 0.5) * off;
    final scale = width * brush.size * (0.35 + 0.65 * full) / BrushStamp.side;
    final cos = math.cos(turn) * scale;
    final sin = math.sin(turn) * scale;
    const half = BrushStamp.side / 2;
    final i = _count++;
    _transforms[i * 4] = cos;
    _transforms[i * 4 + 1] = sin;
    _transforms[i * 4 + 2] = cx - (cos - sin) * half;
    _transforms[i * 4 + 3] = cy - (sin + cos) * half;
    _centers[i * 2] = cx;
    _centers[i * 2 + 1] = cy;
    final alpha = (brush.opacity * (0.4 + 0.6 * full) * 255).round();
    _colors[i] = (alpha << 24) | _rgb;
  }

  /// What the stamp at [index] looks like, for tests.
  @visibleForTesting
  ({double x, double y, double turn, double size, double alpha}) stampAt(
    int index,
  ) {
    final cos = _transforms[index * 4];
    final sin = _transforms[index * 4 + 1];
    return (
      x: _centers[index * 2],
      y: _centers[index * 2 + 1],
      turn: math.atan2(sin, cos),
      size: math.sqrt(cos * cos + sin * sin) * BrushStamp.side,
      alpha: ((_colors[index] >> 24) & 0xFF) / 255,
    );
  }

  void _grow() {
    final size = _colors.length * 2;
    _transforms = Float32List(size * 4)..setAll(0, _transforms);
    _centers = Float32List(size * 2)..setAll(0, _centers);
    _colors = Int32List(size)..setAll(0, _colors);
  }

  /// Paints the stamps in [from]..<[to]. With a [region], those that do not
  /// touch it are passed over; with [most], it stops after so many. Returns
  /// the first one it did not get to, and how many it painted.
  ({int next, int painted}) paint(
    Canvas canvas,
    int from,
    int to, {
    Rect? region,
    int? most,
  }) {
    var end = most == null ? to : math.min(to, from + most);
    var transforms = _transforms;
    var colors = _colors;
    var start = from;
    var painted = end - from;
    if (region != null) {
      final near = region.inflate(width * brush.size / 2);
      final shown = <int>[];
      end = from;
      while (end < to && (most == null || shown.length < most)) {
        if (near.contains(Offset(_centers[end * 2], _centers[end * 2 + 1]))) {
          shown.add(end);
        }
        end++;
      }
      painted = shown.length;
      if (painted < end - from) {
        start = 0;
        transforms = Float32List(painted * 4);
        colors = Int32List(painted);
        for (final (at, i) in shown.indexed) {
          transforms.setRange(at * 4, at * 4 + 4, _transforms, i * 4);
          colors[at] = _colors[i];
        }
      }
    }
    if (painted > 0) {
      canvas.drawRawAtlas(
        image,
        Float32List.sublistView(transforms, start * 4, (start + painted) * 4),
        _wholeStamps(painted),
        Int32List.sublistView(colors, start, start + painted),
        BlendMode.modulate,
        null,
        // The stamps are much larger than they are drawn.
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    return (next: end, painted: painted);
  }

  /// The part of the image each of [count] stamps shows: all of it.
  static Float32List _wholeStamps(int count) {
    if (_sources.length < count * 4) {
      final size = math.max(count, StampBrush.most) * 4;
      _sources = Float32List(size);
      for (var i = 0; i < size; i += 4) {
        _sources[i + 2] = _sources[i + 3] = BrushStamp.side.toDouble();
      }
    }
    return Float32List.sublistView(_sources, 0, count * 4);
  }

  static Float32List _sources = Float32List(0);
}

/// The outline of a dip pen: thin at both ends, full in the middle.
abstract final class DipPen {
  /// How long the thin ends are, in widths.
  static const double reach = 7;

  /// Most corners of a side. A longer line has them further apart.
  static const int _most = 16384;

  static double stepOf(double width) => math.max(1, width * 0.12);

  static BrushThinning thinningOf(double length, double width) {
    final level = BrushThinning.of(length, stepOf(width), _most).level;
    // Corners are at equal distances: halves only.
    return BrushThinning((level + 7) >> 3 << 3);
  }

  /// What softens the edges of the soft pen.
  static double blurOf(double width) => width * 0.09;

  /// The outline between two marks of [line]; between the first and the last
  /// one unless given. Outlines that share a mark share the edge there.
  static Path outline(
    BrushLine line,
    double width, {
    required bool complete,
    int from = 0,
    int? to,
  }) {
    final last = line.count - 1;
    final end = to ?? last;
    final count = end - from + 1;
    final corners = List<Offset>.filled(count * 2, Offset.zero);
    // A line shorter than it is wide is mostly a [drop].
    final thickness = math.min(width, line.length);
    for (var mark = from; mark <= end; mark++) {
      final before = math.max(0, mark - 1);
      final after = math.min(last, mark + 1);
      final dx = line.x(after) - line.x(before);
      final dy = line.y(after) - line.y(before);
      final distance = math.sqrt(dx * dx + dy * dy);
      final half =
          thickness /
          2 *
          brushTaper(
            line.at(mark),
            line.length,
            width * reach,
            complete: complete,
          ) /
          (distance == 0 ? 1 : distance);
      final side = Offset(-dy * half, dx * half);
      final center = Offset(line.x(mark), line.y(mark));
      corners[mark - from] = center + side;
      corners[count * 2 - 1 - (mark - from)] = center - side;
    }
    return Path()..addPolygon(corners, true);
  }

  /// The drop under a line shorter than the brush is wide, whose outline would
  /// be next to nothing; null for a longer one.
  static Path? drop(BrushLine line, double width) {
    final radius = width / 2 * brushDotness(line.length, width);
    if (radius <= 0) return null;
    final middle = line.count ~/ 2;
    return Path()..addOval(
      Rect.fromCircle(
        center: Offset(line.x(middle), line.y(middle)),
        radius: radius,
      ),
    );
  }
}
