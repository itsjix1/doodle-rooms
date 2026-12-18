import 'dart:math' as math;

import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_points.dart';
import 'package:flutter_test/flutter_test.dart';

/// Distance from point i of [points] to the polyline [line].
double _distanceToPolyline(List<double> line, double px, double py) {
  var best = double.infinity;
  for (var i = 0; i + 3 < line.length; i += 2) {
    final ax = line[i], ay = line[i + 1], bx = line[i + 2], by = line[i + 3];
    final dx = bx - ax, dy = by - ay;
    final lengthSq = dx * dx + dy * dy;
    var t = lengthSq == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / lengthSq;
    t = t.clamp(0.0, 1.0);
    final ex = px - (ax + t * dx), ey = py - (ay + t * dy);
    best = math.min(best, math.sqrt(ex * ex + ey * ey));
  }
  if (line.length == 2) {
    best = math.sqrt(math.pow(px - line[0], 2) + math.pow(py - line[1], 2));
  }
  return best;
}

List<double> _wavy(int count, {double amplitude = 40}) => [
  for (var i = 0; i < count; i++) ...[
    100 + i * 0.8,
    700 + amplitude * math.sin(i / 25),
  ],
];

void main() {
  group('simplifyPoints (Ramer–Douglas–Peucker)', () {
    test('a straight line keeps only its ends', () {
      final line = [
        for (var i = 0; i <= 100; i++) ...[i * 5.0, i * 3.0],
      ];
      expect(simplifyPoints(line, tolerance: 0.5), [0, 0, 500, 300]);
    });

    test('a corner is kept', () {
      final corner = [
        for (var i = 0; i <= 10; i++) ...[i * 10.0, 0.0],
        for (var i = 1; i <= 10; i++) ...[100.0, i * 10.0],
      ];
      expect(simplifyPoints(corner, tolerance: 0.5), [0, 0, 100, 0, 100, 100]);
    });

    test('every dropped point is within the tolerance', () {
      final raw = _wavy(800);
      for (final tolerance in [0.25, 0.5, 2.0, 8.0]) {
        final simplified = simplifyPoints(raw, tolerance: tolerance);
        for (var i = 0; i < raw.length; i += 2) {
          expect(
            _distanceToPolyline(simplified, raw[i], raw[i + 1]),
            lessThanOrEqualTo(tolerance + 1e-9),
            reason: 'tolerance $tolerance, point ${i ~/ 2}',
          );
        }
      }
    });

    test('a larger tolerance keeps fewer points', () {
      final raw = _wavy(800);
      final fine = simplifyPoints(raw, tolerance: 0.25).length;
      final coarse = simplifyPoints(raw, tolerance: 4).length;
      expect(fine, lessThan(raw.length));
      expect(coarse, lessThan(fine));
    });

    test('keeps the ends and the order', () {
      final raw = _wavy(300);
      final simplified = simplifyPoints(raw);
      expect(simplified.take(2), raw.take(2));
      expect(simplified.skip(simplified.length - 2), raw.skip(raw.length - 2));
      for (var i = 2; i < simplified.length; i += 2) {
        expect(simplified[i], greaterThan(simplified[i - 2]));
      }
    });

    test('one or two points stay as they are', () {
      expect(simplifyPoints([5, 5]), [5, 5]);
      expect(simplifyPoints([5, 5, 6, 6]), [5, 5, 6, 6]);
    });

    test('handles very long strokes without recursion', () {
      final raw = _wavy(50000, amplitude: 300);
      expect(simplifyPoints(raw).length, lessThan(raw.length));
    });
  });

  group('prepareStrokePoints', () {
    test('rounds to one decimal and drops repeated points', () {
      final pieces = prepareStrokePoints([
        10.04, 20.06, 10.01, 20.09, // same point after rounding
        50.55, 20.0, 100.149, 80.0,
      ], tolerance: 0);
      expect(pieces, [
        [10.0, 20.1, 50.6, 20.0, 100.1, 80.0],
      ]);
    });

    test('a single point stays a dot', () {
      expect(prepareStrokePoints([540.123, 720.987]), [
        [540.1, 721.0],
      ]);
    });

    test('a tap that wobbled a little is still a dot', () {
      expect(prepareStrokePoints([300, 300, 300.02, 300.01]), [
        [300.0, 300.0],
      ]);
    });

    test('clamps points to the canvas plus the margin', () {
      final pieces = prepareStrokePoints([-500, -10, 5000, 2000]);
      expect(pieces.single, [
        -CanvasSpace.margin,
        -10,
        CanvasSpace.width + CanvasSpace.margin,
        CanvasSpace.height + CanvasSpace.margin,
      ]);
    });

    test('never returns -0.0', () {
      final piece = prepareStrokePoints([-0.01, 5, 10, -0.04]).single;
      expect(piece.any((v) => v == 0 && v.isNegative), isFalse);
    });

    test('splits a line that is too long into joined pieces', () {
      // A zigzag RDP cannot simplify: every point is a corner.
      final raw = [
        for (var i = 0; i < 2500; i++) ...[
          (i % 1000).toDouble(),
          i.isEven ? 100.0 : 140.0,
        ],
      ];
      final pieces = prepareStrokePoints(raw, maxValues: 2000);
      expect(pieces.length, 3);
      for (final piece in pieces) {
        expect(piece.length, lessThanOrEqualTo(2000));
        expect(piece.length.isEven, isTrue);
      }
      // Consecutive pieces share their joining point.
      for (var i = 1; i < pieces.length; i++) {
        final previous = pieces[i - 1];
        expect(pieces[i].take(2), previous.skip(previous.length - 2));
      }
      // Together they are the whole line.
      final joined = [
        ...pieces.first,
        for (final piece in pieces.skip(1)) ...piece.skip(2),
      ];
      expect(joined.length, raw.length);
    });

    test('pieces are within the server limit by default', () {
      final raw = [
        for (var i = 0; i < 9000; i++) ...[
          (i % 1000).toDouble(),
          i.isEven ? 100.0 : 140.0,
        ],
      ];
      for (final piece in prepareStrokePoints(raw)) {
        expect(piece.length, lessThanOrEqualTo(CanvasSpace.maxPointValues));
      }
    });
  });

  test('normalizeStrokeWidth keeps widths in range with one decimal', () {
    expect(normalizeStrokeWidth(0.2), 1);
    expect(normalizeStrokeWidth(120), 80);
    expect(normalizeStrokeWidth(7.26), 7.3);
  });
}
