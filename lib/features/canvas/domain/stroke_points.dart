import 'dart:math' as math;
import 'dart:ui';

import 'canvas_space.dart';
import 'stroke.dart';
import 'stroke_brush.dart';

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

/// The points of a stroke of a brush that follows its line (see
/// [StrokeBrush.followsLine]), simplified while it is being drawn.
///
/// [simplifyPoints] over a whole line could drop any point once the finger
/// lifts, and every grain after it would move. Here the raw points are
/// simplified in blocks: those of a full block are [fixed], and only the
/// [tail] still changes. What is saved is what was on screen.
///
/// A line that gets longer than [maxValues] is not split, which would show as
/// a thin gap. All of it is simplified more instead, as often as needed; that
/// is a new [revision].
class BrushPoints {
  BrushPoints({
    this.canvas = CanvasSpace.size,
    this.maxValues = CanvasSpace.maxPointValues,
  }) : assert(maxValues >= 4 && maxValues.isEven);

  /// What is saved for the finished line through [raw].
  static List<double> prepare(
    List<double> raw, {
    Size canvas = CanvasSpace.size,
    int maxValues = CanvasSpace.maxPointValues,
  }) {
    final points = BrushPoints(canvas: canvas, maxValues: maxValues)
      ..update(raw);
    return [...points.fixed, ...points.tail];
  }

  static const int _blockPoints = 32;

  final Size canvas;
  final int maxValues;

  /// Points that stay as they are while the line grows.
  final List<double> fixed = [];

  /// The points after [fixed], up to the finger.
  List<double> tail = const [];

  /// Changes when [fixed] was made again from the start.
  int get revision => _level;
  int _level = 0;

  /// The raw point the last block ended at.
  int _anchor = 0;

  /// Takes in what was added to [raw], the points of the line so far.
  void update(List<double> raw) {
    assert(raw.length >= 2 && raw.length.isEven);
    while (true) {
      final block = _blockPoints << _level;
      if (fixed.isEmpty) _add(fixed, _clamped(raw, 0, 0));
      final last = raw.length ~/ 2 - 1;
      while (last - _anchor >= block) {
        _add(fixed, _simplified(raw, _anchor, _anchor + block));
        _anchor += block;
      }
      tail = [];
      if (last > _anchor) {
        _add(tail, _simplified(raw, _anchor, last), after: fixed);
      }
      if (fixed.length + tail.length <= maxValues) return;
      _level++;
      _anchor = 0;
      fixed.clear();
    }
  }

  List<double> _simplified(List<double> raw, int from, int to) =>
      simplifyPoints(
        _clamped(raw, from, to),
        tolerance: kSimplifyTolerance * math.pow(1.5, _level),
      );

  List<double> _clamped(List<double> raw, int from, int to) {
    const m = CanvasSpace.margin;
    return [
      for (var i = from; i <= to; i++) ...[
        raw[i * 2].clamp(-m, canvas.width + m),
        raw[i * 2 + 1].clamp(-m, canvas.height + m),
      ],
    ];
  }

  /// Adds [points] to [list], rounded and without repeated ones.
  static void _add(
    List<double> list,
    List<double> points, {
    List<double>? after,
  }) {
    for (var i = 0; i < points.length; i += 2) {
      final x = roundToTenth(points[i]);
      final y = roundToTenth(points[i + 1]);
      final before = list.isEmpty ? after ?? list : list;
      final n = before.length;
      if (n >= 2 && before[n - 2] == x && before[n - 1] == y) continue;
      list
        ..add(x)
        ..add(y);
    }
  }
}

/// The strokes saved for a line drawn through [points] (raw, one
/// decimal): prepared with [prepareStrokePoints], the first piece keeping
/// [id] and the others (a very long line is split) getting ids from
/// [newId]; or a single one prepared with [BrushPoints]. Every device turns
/// the same points into the same strokes.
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
  final whole =
      tool == StrokeTool.pen && (StrokeBrush.byId(brush)?.followsLine ?? false);
  final pieces = whole
      ? [BrushPoints.prepare(points, canvas: canvas)]
      : prepareStrokePoints(points, canvas: canvas);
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
