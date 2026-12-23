import 'dart:math' as math;
import 'dart:ui';

/// Most stars of one stroke. A longer line spreads them out, so that no stroke
/// of another member can be slow to draw.
const int kMaxBrushMarks = 3000;

/// The line through [points], rounded at the corners like a plain stroke: all
/// of it, or the stretch between the middles of the segments after the points
/// [from] and [to]. Null for a dot.
PathMetric? _centerLine(List<double> points, {int from = 0, int? to}) {
  final count = points.length ~/ 2;
  if (count < 2) return null;
  Offset at(int i) => Offset(points[i * 2], points[i * 2 + 1]);
  Offset middle(int i) => Offset.lerp(at(i), at(i + 1), 0.5)!;
  final start = from == 0 ? at(0) : middle(from);
  final path = Path()..moveTo(start.dx, start.dy);
  for (var i = from + 1; i < (to == null ? count - 1 : to + 1); i++) {
    final corner = at(i);
    final next = middle(i);
    path.quadraticBezierTo(corner.dx, corner.dy, next.dx, next.dy);
  }
  if (to == null) {
    path.lineTo(points[count * 2 - 2], points[count * 2 - 1]);
  }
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
  final line = _centerLine(points);
  if (line == null) {
    _addStar(path, Offset(points[0], points[1]), width * 0.7, 0);
    return path;
  }
  _addStars(path, line, width, _spacing(line, width * _starSpacing));
  return path;
}

/// Distance between two stars, in widths.
const double _starSpacing = 1.7;

/// The stars along [line], which starts [before] after the start of the stroke.
void _addStars(
  Path path,
  PathMetric line,
  double width,
  double step, {
  double before = 0,
}) {
  for (var index = (before / step).ceil(); ; index++) {
    final at = index * step - before;
    if (at > line.length) return;
    final tangent = line.getTangentForOffset(at);
    if (tangent == null) continue;
    _addStar(
      path,
      tangent.position,
      index.isEven ? width * 0.7 : width * 0.45,
      index * 0.5,
    );
  }
}

void _addStar(Path path, Offset center, double radius, double turn) =>
    path.addPolygon([
      for (var i = 0; i < 10; i++)
        center +
            Offset.fromDirection(
              turn - math.pi / 2 + i * math.pi / 5,
              i.isEven ? radius : radius * 0.45,
            ),
    ], true);

/// [starsPath] of a stroke that gets longer: the stars that stay where they
/// are, are kept.
///
/// With more than [kMaxBrushMarks], all of them have to move apart. Here they
/// do so now and then, a little further than needed, and not with every point.
class GrowingStars {
  GrowingStars(this.width) : _step = width * _starSpacing;

  static const int _stretch = 300;

  final double width;
  double _step;
  Path _kept = Path();
  int _keptPoints = 0;
  double _keptLength = 0;

  Path of(List<double> points) {
    while (points.length ~/ 2 - _keptPoints > _stretch * 2) {
      final end = _keptPoints + _stretch;
      final line = _centerLine(points, from: _keptPoints, to: end);
      _keptPoints = end;
      if (line == null) continue;
      _addStars(_kept, line, width, _step, before: _keptLength);
      _keptLength += line.length;
    }
    if (_keptPoints == 0) return starsPath(points, width);
    final path = Path.from(_kept);
    final rest = _centerLine(points, from: _keptPoints);
    if (rest == null) return path;
    final length = _keptLength + rest.length;
    if (length > _step * kMaxBrushMarks) {
      _step = length / kMaxBrushMarks * 1.1;
      _kept = Path();
      _keptPoints = 0;
      _keptLength = 0;
      return of(points);
    }
    _addStars(path, rest, width, _step, before: _keptLength);
    return path;
  }
}
