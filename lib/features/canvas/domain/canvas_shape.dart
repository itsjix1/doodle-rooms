import 'dart:math' as math;
import 'dart:ui';

import 'canvas_space.dart';
import 'stroke_points.dart';

/// What the pen and the marker draw when a finger is dragged from one place to
/// another, instead of following it.
enum CanvasShape {
  line,
  arrow,
  rectangle,
  square,

  /// A rectangle with round corners.
  rounded,
  circle,
  ellipse,
  hexagon,

  /// A speech bubble.
  bubble,
}

/// A drag that ends closer to its start, in logical units, draws no shape.
const double kMinShapeDrag = 6;

/// Lines and arrows are drawn at multiples of this angle...
const double _snapStep = math.pi / 12;

/// ...when they are closer to one than this.
const double _snapWithin = math.pi / 60;

/// The points of [shape], dragged from [from] to [to] with a line [width]
/// wide, as they are saved: a flat list with one decimal, to be painted from
/// point to point. Null when the drag is shorter than [kMinShapeDrag].
///
/// What lies further outside the [canvas] than a point may be is moved to that
/// limit, where its ink cannot be seen. The rest stays exactly where it is.
List<double>? shapePoints(
  CanvasShape shape,
  Offset from,
  Offset to, {
  required double width,
  Size canvas = CanvasSpace.size,
}) {
  if ((to - from).distance < kMinShapeDrag) return null;
  final points = <double>[];
  for (final point in _within(canvas, _outline(shape, from, to, width))) {
    final x = roundToTenth(point.dx);
    final y = roundToTenth(point.dy);
    final n = points.length;
    if (n >= 2 && points[n - 2] == x && points[n - 1] == y) continue;
    points
      ..add(x)
      ..add(y);
  }
  return points;
}

List<Offset> _outline(CanvasShape shape, Offset from, Offset to, double width) {
  switch (shape) {
    case CanvasShape.line || CanvasShape.arrow:
      final drag = to - from;
      final nearest = (drag.direction / _snapStep).round() * _snapStep;
      final angle = (drag.direction - nearest).abs() < _snapWithin
          ? nearest
          : drag.direction;
      final tip = from + Offset.fromDirection(angle, drag.distance);
      if (shape == CanvasShape.line) return [from, tip];
      final head = math.min(drag.distance * 0.45, math.max(24.0, width * 3.2));
      Offset wing(double turn) =>
          tip - Offset.fromDirection(angle + turn, head);
      // In one go: the shaft, a wing, back to the tip and the other wing.
      return [from, tip, wing(0.55), tip, wing(-0.55)];
    case CanvasShape.square || CanvasShape.circle:
      // Equal sides, towards the finger.
      final drag = to - from;
      final side = math.max(drag.dx.abs(), drag.dy.abs());
      final corner =
          from + Offset(drag.dx < 0 ? -side : side, drag.dy < 0 ? -side : side);
      return _outlineIn(shape, Rect.fromPoints(from, corner));
    case _:
      return _outlineIn(shape, Rect.fromPoints(from, to));
  }
}

const double _quarter = math.pi / 2;

List<Offset> _outlineIn(CanvasShape shape, Rect box) {
  switch (shape) {
    case CanvasShape.rounded:
      final radius = box.shortestSide * 0.22;
      final inner = box.deflate(radius);
      List<Offset> corner(Offset center, int quarter) => _arc(
        center,
        radius,
        radius,
        from: quarter * _quarter,
        to: (quarter + 1) * _quarter,
        steps: 8,
      );
      final corners = [
        ...corner(inner.topRight, -1),
        ...corner(inner.bottomRight, 0),
        ...corner(inner.bottomLeft, 1),
        ...corner(inner.topLeft, 2),
      ];
      return [...corners, corners.first];
    case CanvasShape.circle || CanvasShape.ellipse:
      return _arc(
        box.center,
        box.width / 2,
        box.height / 2,
        from: -_quarter,
        to: 3 * _quarter,
        steps: 72,
      );
    case CanvasShape.hexagon:
      // As wide and as high as the box.
      final corners = [
        for (var i = 0; i < 6; i++)
          box.center +
              Offset(
                box.width /
                    2 *
                    math.sin(i * math.pi / 3) /
                    math.sin(math.pi / 3),
                -box.height / 2 * math.cos(i * math.pi / 3),
              ),
      ];
      return [...corners, corners.first];
    case CanvasShape.bubble:
      // An ellipse that is open at the lower left, for the tail.
      final height = box.height * 0.82;
      final bubble = _arc(
        Offset(box.center.dx, box.top + height / 2),
        box.width / 2,
        height / 2,
        from: _quarter + 0.35,
        to: _quarter + 0.95 - 4 * _quarter,
        steps: 72,
      );
      return [
        ...bubble,
        Offset(box.left + box.width * 0.12, box.bottom),
        bubble.first,
      ];
    case _:
      return [
        box.topLeft,
        box.topRight,
        box.bottomRight,
        box.bottomLeft,
        box.topLeft,
      ];
  }
}

List<Offset> _arc(
  Offset center,
  double radiusX,
  double radiusY, {
  required double from,
  required double to,
  required int steps,
}) => [
  for (var i = 0; i <= steps; i++)
    center +
        Offset(
          radiusX * math.cos(from + (to - from) * i / steps),
          radiusY * math.sin(from + (to - from) * i / steps),
        ),
];

/// [line] with everything beyond the margin of [canvas] moved onto its edge.
///
/// Moving only the points would also bend what can be seen of the sides that
/// lead there, so each side is cut where it crosses the edge first.
List<Offset> _within(Size canvas, List<Offset> line) {
  final area = (Offset.zero & canvas).inflate(CanvasSpace.margin);
  bool isInside(Offset p) =>
      p.dx >= area.left &&
      p.dx <= area.right &&
      p.dy >= area.top &&
      p.dy <= area.bottom;
  if (line.every(isInside)) return line;

  final points = [line.first];
  for (var i = 1; i < line.length; i++) {
    final from = line[i - 1];
    final side = line[i] - from;
    final cuts = [
      if (side.dx != 0) ...[
        (area.left - from.dx) / side.dx,
        (area.right - from.dx) / side.dx,
      ],
      if (side.dy != 0) ...[
        (area.top - from.dy) / side.dy,
        (area.bottom - from.dy) / side.dy,
      ],
    ]..sort();
    points
      ..addAll([
        for (final cut in cuts)
          if (cut > 0 && cut < 1) from + side * cut,
      ])
      ..add(line[i]);
  }
  return [
    for (final p in points)
      Offset(
        p.dx.clamp(area.left, area.right),
        p.dy.clamp(area.top, area.bottom),
      ),
  ];
}
