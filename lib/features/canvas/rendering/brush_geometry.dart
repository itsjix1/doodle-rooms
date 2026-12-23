import 'dart:math' as math;
import 'dart:ui';

/// Most stars of one stroke. A longer line spreads them out, so that no stroke
/// of another member can be slow to draw.
const int kMaxBrushMarks = 3000;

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

/// The filled shape of a stroke of the stars brush through [points] (flat,
/// logical units).
///
/// Depends on the points and the width only, so it looks the same on every
/// device.
Path starsPath(List<double> points, double width) {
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
