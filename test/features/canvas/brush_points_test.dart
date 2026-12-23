import 'dart:math' as math;
import 'dart:ui';

import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_points.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/live/domain/live_stroke_book.dart';
import 'package:flutter_test/flutter_test.dart';

/// [count] points of a scribble all over the canvas.
List<double> _scribble(int count) => [
  for (var i = 0; i < count; i++) ...[
    roundToTenth(540 + 500 * math.sin(i / 23) * math.cos(i / 310)),
    roundToTenth(720 + 650 * math.sin(i / 31)),
  ],
];

List<Stroke> _strokes(
  List<double> points, {
  String? brush,
  StrokeTool tool = StrokeTool.pen,
}) {
  var next = 0;
  return strokesFromPoints(
    id: 'first',
    tool: tool,
    color: const Color(0xFF1E1E24),
    width: 8,
    points: points,
    brush: brush,
    newId: () => 'n${next++}',
  );
}

void main() {
  test('points that are fixed stay, and the end is what is saved', () {
    final raw = _scribble(700);
    final live = BrushPoints();
    var fixed = <double>[];
    for (var count = 1; count <= 700; count++) {
      final soFar = raw.sublist(0, count * 2);
      live.update(soFar);
      expect(live.fixed.sublist(0, fixed.length), fixed);
      fixed = [...live.fixed];
      expect([...live.fixed, ...live.tail], BrushPoints.prepare(soFar));
    }
    expect(live.revision, 0);
    expect(fixed.length + live.tail.length, lessThan(raw.length ~/ 2));
  });

  test('a straight line keeps few points', () {
    final points = BrushPoints.prepare([
      for (var i = 0; i < 320; i++) ...[i * 3.0, 100.0],
    ]);
    expect(points.length ~/ 2, lessThanOrEqualTo(12));
    expect(points.last, 100);
    expect(points[points.length - 2], 319 * 3);
  });

  test('a line too long for one stroke is simplified more, not split', () {
    final raw = _scribble(30000);
    for (final brush in StrokeBrush.values) {
      final strokes = _strokes(raw, brush: brush.id);
      if (!brush.followsLine) {
        expect(strokes.length, greaterThan(1));
        continue;
      }
      final points = strokes.single.points;
      expect(points.length, lessThanOrEqualTo(CanvasSpace.maxPointValues));
      expect(points.sublist(0, 2), raw.sublist(0, 2));
      expect(points.sublist(points.length - 2), raw.sublist(raw.length - 2));
    }
    // The others are still split.
    expect(_strokes(raw).length, greaterThan(1));
    expect(_strokes(raw, tool: StrokeTool.marker).length, greaterThan(1));
    expect(_strokes(raw, brush: 'brush_of_tomorrow').length, greaterThan(1));
  });

  test('while it is drawn, a line gets simpler only now and then', () {
    final raw = <double>[];
    final all = _scribble(30000);
    final live = BrushPoints();
    var changes = 0;
    var revision = 0;
    for (var i = 0; i < all.length; i += 60) {
      raw.addAll(all.sublist(i, i + 60));
      live.update(raw);
      if (live.revision != revision) changes++;
      revision = live.revision;
      expect(
        live.fixed.length + live.tail.length,
        lessThanOrEqualTo(CanvasSpace.maxPointValues),
      );
    }
    expect(changes, inInclusiveRange(1, 12));
    expect([...live.fixed, ...live.tail], BrushPoints.prepare(raw));
  });

  test('repeated points go, and none is far outside the canvas', () {
    expect(BrushPoints.prepare([5, 5, 5, 5, 5, 5]), [5, 5]);
    expect(BrushPoints.prepare([-500, 5, 5000, 5]), [-40, 5, 1120, 5]);
  });

  test('the other members make the same single stroke of it', () {
    final raw = _scribble(9000);
    final book = LiveStrokeBook()
      ..begin(
        'u',
        const StrokeBeginMessage(
          id: 'first',
          tool: StrokeTool.pen,
          color: Color(0xFF1E1E24),
          width: 8,
          brush: 'brush_pencil',
        ),
      );
    for (var i = 0; i < 9000; i += 500) {
      book.addPoints(
        'u',
        StrokePointsMessage(
          id: 'first',
          index: i,
          points: raw.sublist(i * 2, i * 2 + 1000),
        ),
      );
    }
    final received = book.end('u', StrokeEndMessage(id: 'first', count: 9000));
    expect(received, _strokes(raw, brush: 'brush_pencil'));
  });
}
