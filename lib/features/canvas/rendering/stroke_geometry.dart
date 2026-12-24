import 'dart:ui';

import 'package:perfect_freehand/perfect_freehand.dart';

import '../domain/stroke.dart';

/// Opacity of marker ink.
const double kMarkerOpacity = 0.45;

/// The filled outline of a stroke through [points] (flat, logical units),
/// smoothed by perfect_freehand.
///
/// Width does not depend on speed: pressure is not simulated, so a stroke
/// looks exactly the same while it is drawn, after it is simplified and
/// saved, and on every other device. [complete] is false while the finger
/// is still down (the end follows the finger instead of being capped).
Path strokeOutlinePath(
  List<double> points,
  double width, {
  bool complete = true,
}) {
  final input = <PointVector>[
    for (var i = 0; i + 1 < points.length; i += 2)
      PointVector(points[i], points[i + 1]),
  ];
  final outline = getStroke(
    input,
    options: StrokeOptions(
      size: width,
      thinning: 0,
      smoothing: 0.6,
      // Input is already smoothed as it is drawn (see CanvasController),
      // so the saved points are the drawn shape.
      streamline: 0,
      simulatePressure: false,
      isComplete: complete,
    ),
  );
  return _pathFromOutline(outline);
}

/// A closed path through the outline's points, with quadratic curves
/// between their midpoints so the edge stays smooth.
Path _pathFromOutline(List<Offset> outline) {
  final path = Path()..fillType = PathFillType.nonZero;
  if (outline.isEmpty) return path;
  if (outline.length < 3) {
    // Degenerate: perfect_freehand gives a polygon for any input, but stay
    // safe.
    final p = outline.first;
    return path..addOval(Rect.fromCircle(center: p, radius: 0.5));
  }
  final first = outline.first;
  final second = outline[1];
  path.moveTo((first.dx + second.dx) / 2, (first.dy + second.dy) / 2);
  for (var i = 1; i < outline.length; i++) {
    final p0 = outline[i];
    final p1 = outline[(i + 1) % outline.length];
    path.quadraticBezierTo(
      p0.dx,
      p0.dy,
      (p0.dx + p1.dx) / 2,
      (p0.dy + p1.dy) / 2,
    );
  }
  path.close();
  return path;
}

/// The line of a shape through [points] (flat, logical units), exactly as they
/// are. To be painted with [shapePaint].
Path shapePath(List<double> points) {
  final path = Path()..moveTo(points[0], points[1]);
  for (var i = 2; i + 1 < points.length; i += 2) {
    path.lineTo(points[i], points[i + 1]);
  }
  return path;
}

/// Paint for a [shapePath]: a line [width] wide. It is one path, so ink one can
/// see through is as light where it crosses itself as anywhere else.
Paint shapePaint(StrokeTool tool, Color color, double width) =>
    strokePaint(tool, color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

/// Paint for a stroke's outline. The eraser clears the ink layer it is
/// drawn on (the paper is painted outside that layer, so it stays).
Paint strokePaint(StrokeTool tool, Color color) {
  final paint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.fill;
  switch (tool) {
    case StrokeTool.pen:
      paint.color = color;
    case StrokeTool.marker:
      paint.color = color.withValues(alpha: kMarkerOpacity);
    case StrokeTool.eraser:
      paint
        ..color = const Color(0xFF000000)
        ..blendMode = BlendMode.clear;
  }
  return paint;
}
