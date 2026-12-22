import 'dart:math' as math;
import 'dart:ui';

import '../domain/stroke_brush.dart';
import 'stroke_geometry.dart';

/// Most marks (dashes, beads, stars) of one stroke. A longer line spreads
/// them out, so that no stroke of another member can be slow to draw.
const int kMaxBrushMarks = 3000;

/// The filled shape of a stroke of [brush] through [points] (flat, logical
/// units): one path in one colour, like a plain stroke.
///
/// Depends on the points and the width only, so it looks the same on every
/// device.
Path brushPath(
  StrokeBrush brush,
  List<double> points,
  double width, {
  bool complete = true,
}) => switch (brush) {
  StrokeBrush.dashes => _dashes(points, width),
  StrokeBrush.beads => _beads(points, width),
  StrokeBrush.ribbon => _ribbon(points, width),
  StrokeBrush.twin => _twin(points, width, complete: complete),
  StrokeBrush.stars => _stars(points, width),
};

/// The line through [points], rounded at the corners like a plain stroke.
/// Null for a dot.
PathMetric? _centerLine(List<double> points) {
  final count = points.length ~/ 2;
  if (count < 2) return null;
  Offset at(int i) => Offset(points[i * 2], points[i * 2 + 1]);
  final path = Path()..moveTo(points[0], points[1]);
  for (var i = 1; i < count - 1; i++) {
    final corner = at(i);
    final next = Offset.lerp(corner, at(i + 1), 0.5)!;
    path.quadraticBezierTo(corner.dx, corner.dy, next.dx, next.dy);
  }
  path.lineTo(points[count * 2 - 2], points[count * 2 - 1]);
  final metric = path.computeMetrics().firstOrNull;
  return metric == null || metric.length == 0 ? null : metric;
}

double _spacing(PathMetric line, double wanted) =>
    math.max(wanted, line.length / kMaxBrushMarks);

Path _dashes(List<double> points, double width) {
  final line = _centerLine(points);
  if (line == null) return strokeOutlinePath(points, width);
  // Its round ends make a dash longer by the width.
  final dash = width * 1.6;
  final step = _spacing(line, width * 3.6);
  final path = Path();
  for (var start = 0.0; start < line.length; start += step) {
    final end = math.min(start + dash, line.length);
    final pieces = math.max(1, ((end - start) / width * 3).ceil());
    path.addPath(
      strokeOutlinePath([
        for (var i = 0; i <= pieces; i++)
          if (line.getTangentForOffset(start + (end - start) * i / pieces)
              case final tangent?) ...[
            tangent.position.dx,
            tangent.position.dy,
          ],
      ], width),
      Offset.zero,
    );
  }
  return path;
}

Path _beads(List<double> points, double width) {
  final line = _centerLine(points);
  final path = Path();
  void bead(Offset center, double size) =>
      path.addOval(Rect.fromCircle(center: center, radius: size / 2));
  if (line == null) {
    bead(Offset(points[0], points[1]), width);
    return path;
  }
  final step = _spacing(line, width * 1.05);
  var index = 0;
  for (var at = 0.0; at <= line.length; at += step) {
    final tangent = line.getTangentForOffset(at);
    // A large one, then a small one.
    if (tangent != null) {
      bead(tangent.position, index.isEven ? width : width * 0.55);
    }
    index++;
  }
  return path;
}

/// A flat nib held at an angle: thick one way, thin the other.
Path _ribbon(List<double> points, double width) {
  const angle = -math.pi / 4;
  final along = Offset(math.cos(angle), math.sin(angle)) * (width / 2);
  final across = Offset(-along.dy, along.dx) * 0.2;
  final nib = [along + across, across - along, -along - across, along - across];
  Offset at(int i) => Offset(points[i * 2], points[i * 2 + 1]);

  final path = Path()..fillType = PathFillType.nonZero;
  final count = points.length ~/ 2;
  if (count == 1) {
    return path..addPolygon([for (final c in nib) at(0) + c], true);
  }
  for (var i = 1; i < count; i++) {
    path.addPolygon(
      _hull([
        for (final c in nib) ...[at(i - 1) + c, at(i) + c],
      ]),
      true,
    );
  }
  return path;
}

/// The convex hull of [points], always in the same direction, so that hulls
/// that overlap never cancel out.
List<Offset> _hull(List<Offset> points) {
  final sorted = [
    ...points,
  ]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  double turn(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  List<Offset> half(Iterable<Offset> from) {
    final chain = <Offset>[];
    for (final p in from) {
      while (chain.length >= 2 &&
          turn(chain[chain.length - 2], chain.last, p) <= 0) {
        chain.removeLast();
      }
      chain.add(p);
    }
    return chain..removeLast();
  }

  return [...half(sorted), ...half(sorted.reversed)];
}

/// Two thin lines side by side.
Path _twin(List<double> points, double width, {required bool complete}) {
  final count = points.length ~/ 2;
  final thin = math.max(width * 0.32, 0.6);
  final offset = (width - thin) / 2;
  Offset at(int i) => Offset(points[i * 2], points[i * 2 + 1]);
  final sides = [<double>[], <double>[]];
  var normal = const Offset(0, 1);
  for (var i = 0; i < count; i++) {
    final direction = at(math.min(i + 1, count - 1)) - at(math.max(i - 1, 0));
    if (direction.distance > 0) {
      normal = Offset(-direction.dy, direction.dx) / direction.distance;
    }
    for (final (side, sign) in const [(0, 1.0), (1, -1.0)]) {
      final p = at(i) + normal * (offset * sign);
      sides[side]
        ..add(p.dx)
        ..add(p.dy);
    }
  }
  return Path()
    ..addPath(
      strokeOutlinePath(sides[0], thin, complete: complete),
      Offset.zero,
    )
    ..addPath(
      strokeOutlinePath(sides[1], thin, complete: complete),
      Offset.zero,
    );
}

Path _stars(List<double> points, double width) {
  final path = Path();
  void star(Offset center, double radius, double turn) => path.addPolygon([
    for (var i = 0; i < 10; i++)
      center +
          Offset.fromDirection(
            turn - math.pi / 2 + i * math.pi / 5,
            i.isEven ? radius : radius * 0.45,
          ),
  ], true);

  final line = _centerLine(points);
  if (line == null) {
    star(Offset(points[0], points[1]), width * 0.7, 0);
    return path;
  }
  final step = _spacing(line, width * 1.7);
  var index = 0;
  for (var at = 0.0; at <= line.length; at += step) {
    final tangent = line.getTangentForOffset(at);
    if (tangent != null) {
      star(
        tangent.position,
        index.isEven ? width * 0.7 : width * 0.45,
        index * 0.5,
      );
    }
    index++;
  }
  return path;
}
