import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_stamps.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/live_rooms.dart';

/// What two other members drawing without lifting their fingers cost here, in
/// each frame. Real time, so the limits are generous: a phone is slower, but
/// runs compiled code. Run with --reporter expanded to read the numbers.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const screen = ui.Size(360, 480);
  const seconds = 40;

  for (final brush in [
    StrokeBrush.spray,
    StrokeBrush.pencil,
    StrokeBrush.stars,
    null,
  ]) {
    final name = brush?.id ?? 'plain line';
    test('$name: receiving and painting keep up', () async {
      await BrushStamps.load();
      final receiving = <int>[];
      final painting = <int>[];
      LiveRooms.run((rooms) {
        final here = rooms.join(1);
        final others = [rooms.join(2), rooms.join(3)];
        here.canvas.setViewportSize(screen);
        final cache = InkCache();
        final painter = CanvasPainter(
          controller: here.canvas,
          cache: cache,
          devicePixelRatio: 3,
        );
        for (final (i, other) in others.indexed) {
          other.canvas
            ..setBrush(brush?.id)
            ..strokeStart(ui.Offset(100, 200.0 + i * 200));
        }
        final watch = Stopwatch();
        for (var frame = 1; frame <= seconds * 60; frame++) {
          for (final (i, other) in others.indexed) {
            for (final step in [frame * 2 - 1, frame * 2]) {
              other.canvas.strokeUpdate(
                ui.Offset(
                  270 + 200 * math.sin(step / 40 + i),
                  360 + 260 * math.cos(step / 57 + i * 2),
                ),
              );
            }
          }
          // Everything of all three devices: more than what this one does.
          watch
            ..reset()
            ..start();
          rooms.wait(1 / 60);
          receiving.add(watch.elapsedMicroseconds);
          final recorder = ui.PictureRecorder();
          watch.reset();
          painter.paint(ui.Canvas(recorder), screen);
          final picture = recorder.endRecording();
          painting.add(watch.elapsedMicroseconds);
          picture.dispose();
        }
        expect(here.livePoints, hasLength(2));
        expect(here.livePoints.first, greaterThan(seconds * 100));
        cache.dispose();
      });

      String line(String what, List<int> all) {
        String of(Iterable<int> part) {
          final sorted = part.toList()..sort();
          String ms(int i) => (sorted[i] / 1000).toStringAsFixed(2);
          return 'median ${ms(sorted.length ~/ 2)}, '
              '99% ${ms(sorted.length * 99 ~/ 100)}, most ${ms(sorted.length - 1)}';
        }

        final tenth = all.length ~/ 10;
        return '$name, $what in ms: start ${of(all.skip(60).take(tenth))}; '
            'end ${of(all.skip(all.length - tenth))}';
      }

      // ignore: avoid_print
      print('${line('receiving', receiving)}\n${line('painting', painting)}');
      double median(List<int> all) =>
          (all.skip(all.length * 9 ~/ 10).toList()..sort())[all.length ~/ 20] /
          1000;
      expect(median(receiving) + median(painting), lessThan(16));
    });
  }
}
