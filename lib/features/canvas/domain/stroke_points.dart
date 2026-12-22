import 'dart:math' as math;
import 'dart:ui';

import 'canvas_space.dart';
import 'stroke.dart';

/// Default Ramer–Douglas–Peucker tolerance, in logical canvas units: points
/// closer than this to the simplified line are dropped. Half a unit is
/// below what the eye can see at zoom 1 on a phone, and still removes most
/// of the points of straight and gently curved lines.
const double kSimplifyTolerance = 0.5;

/// Simplifies a flat [x1, y1, x2, y2, ...] polyline with
/// Ramer–Douglas–Peucker: keeps the end points, and every point that lies
/// further than [tolerance] from the line through the points kept around
/// it. Every dropped point is within [tolerance] of the result.
///
/// Iterative, so very long strokes cannot overflow the stack.
List<double> simplifyPoints(
  List<double> points, {
  double tolerance = kSimplifyTolerance,
}) {
  assert(points.length.isEven);
  final count = points.length ~/ 2;
  if (count <= 2 || tolerance <= 0) return List.of(points);

  final keep = List<bool>.filled(count, false);
  keep[0] = true;
  keep[count - 1] = true;
  final tolSq = tolerance * tolerance;

  final stack = <(int, int)>[(0, count - 1)];
  while (stack.isNotEmpty) {
    final (first, last) = stack.removeLast();
    if (last - first < 2) continue;

    var maxDistSq = -1.0;
    var index = -1;
    for (var i = first + 1; i < last; i++) {
      final d = _segmentDistanceSq(
        points[i * 2],
        points[i * 2 + 1],
        points[first * 2],
        points[first * 2 + 1],
        points[last * 2],
        points[last * 2 + 1],
      );
      if (d > maxDistSq) {
        maxDistSq = d;
        index = i;
      }
    }
    if (maxDistSq > tolSq) {
      keep[index] = true;
      stack
        ..add((first, index))
        ..add((index, last));
    }
  }

  return [
    for (var i = 0; i < count; i++)
      if (keep[i]) ...[points[i * 2], points[i * 2 + 1]],
  ];
}

/// Squared distance from (px, py) to the segment (ax, ay)-(bx, by).
double _segmentDistanceSq(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax;
  final dy = by - ay;
  final lengthSq = dx * dx + dy * dy;
  var t = lengthSq == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / lengthSq;
  t = t.clamp(0.0, 1.0);
  final ex = px - (ax + t * dx);
  final ey = py - (ay + t * dy);
  return ex * ex + ey * ey;
}

/// [value] rounded to one decimal, the precision the server stores.
double roundToTenth(double value) {
  final rounded = (value * 10).round() / 10;
  // No "-0.0" in the JSON.
  return rounded == 0 ? 0 : rounded;
}

/// Brush width as saved: within the allowed range, one decimal.
double normalizeStrokeWidth(double width) => roundToTenth(
  width.clamp(CanvasSpace.minStrokeWidth, CanvasSpace.maxStrokeWidth),
);

/// Turns the raw points of a finished stroke into what is saved:
///
/// 1. every point is clamped to the [canvas] plus [CanvasSpace.margin];
/// 2. the line is simplified with [simplifyPoints];
/// 3. coordinates are rounded to one decimal and repeated points dropped;
/// 4. a line longer than [CanvasSpace.maxPointValues] values is split into
///    consecutive pieces that share their joining point, so it looks the
///    same.
///
/// Returns at least one piece; a single point stays a single point (a dot).
List<List<double>> prepareStrokePoints(
  List<double> raw, {
  double tolerance = kSimplifyTolerance,
  int maxValues = CanvasSpace.maxPointValues,
  Size canvas = CanvasSpace.size,
}) {
  assert(raw.length >= 2 && raw.length.isEven);
  assert(maxValues >= 4 && maxValues.isEven);
  const m = CanvasSpace.margin;
  final clamped = [
    for (var i = 0; i < raw.length; i += 2) ...[
      raw[i].clamp(-m, canvas.width + m),
      raw[i + 1].clamp(-m, canvas.height + m),
    ],
  ];

  final simplified = simplifyPoints(clamped, tolerance: tolerance);

  final rounded = <double>[];
  for (var i = 0; i < simplified.length; i += 2) {
    final x = roundToTenth(simplified[i]);
    final y = roundToTenth(simplified[i + 1]);
    final n = rounded.length;
    if (n >= 2 && rounded[n - 2] == x && rounded[n - 1] == y) continue;
    rounded
      ..add(x)
      ..add(y);
  }

  if (rounded.length <= maxValues) return [rounded];

  final pieces = <List<double>>[];
  var start = 0;
  while (start < rounded.length - 2) {
    final end = math.min(start + maxValues, rounded.length);
    pieces.add(rounded.sublist(start, end));
    // The next piece starts at this piece's last point.
    start = end - 2;
  }
  return pieces;
}

/// The strokes saved for a line drawn through [points] (raw, one
/// decimal): prepared with [prepareStrokePoints], the first piece keeping
/// [id] and the others (a very long line is split) getting ids from
/// [newId]. Every device turns the same points into the same strokes.
List<Stroke> strokesFromPoints({
  required String id,
  required StrokeTool tool,
  required Color color,
  required double width,
  required List<double> points,
  required String Function() newId,
  String? brush,
  Size canvas = CanvasSpace.size,
}) {
  final normalized = normalizeStrokeWidth(width);
  final pieces = prepareStrokePoints(points, canvas: canvas);
  return [
    for (var i = 0; i < pieces.length; i++)
      Stroke(
        id: i == 0 ? id : newId(),
        tool: tool,
        color: color,
        width: normalized,
        points: pieces[i],
        brush: brush,
      ),
  ];
}
