import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_stamps.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/live_rooms.dart';

/// What a large board costs a device while two others draw on it and save now
/// and then, with messages that come late and out of order. Real time, and
/// painted without a graphics chip: the numbers are there to be compared. Run
/// with --reporter expanded to read them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const screen = ui.Size(360, 480);
  const ratio = 2.0;
  const strokesOnBoard = 5000;
  const seconds = 40;

  /// A drawing like people make them; every tenth stroke has a brush of its
  /// own [withBrushes].
  List<Stroke> drawing(int count, {required bool withBrushes}) {
    final random = math.Random(5);
    final brushes = [
      StrokeBrush.pencil,
      StrokeBrush.spray,
      StrokeBrush.dip,
      StrokeBrush.dipSoft,
      StrokeBrush.stars,
    ];
    return [
      for (var i = 0; i < count; i++)
        () {
          var at = ui.Offset(
            80 + random.nextDouble() * 900,
            80 + random.nextDouble() * 1250,
          );
          var angle = random.nextDouble() * 6;
          final points = <double>[];
          for (var p = 0; p < 6 + random.nextInt(40); p++) {
            points
              ..add((at.dx.clamp(0, 1080) * 10).round() / 10)
              ..add((at.dy.clamp(0, 1440) * 10).round() / 10);
            angle += random.nextDouble() - 0.5;
            at += ui.Offset.fromDirection(angle, 9);
          }
          final tool = switch (i % 10) {
            3 || 6 => StrokeTool.marker,
            8 => StrokeTool.eraser,
            _ => StrokeTool.pen,
          };
          return Stroke(
            id: const Uuid().v4(),
            tool: tool,
            color: ui.Color(0xFF000000 | random.nextInt(0xFFFFFF)),
            width: tool == StrokeTool.pen ? 8 : 30,
            points: points,
            brush: withBrushes && i % 10 == 0
                ? brushes[i ~/ 10 % brushes.length].id
                : null,
          );
        }(),
    ];
  }

  String ms(num micros) => (micros / 1000).toStringAsFixed(1);
  String times(List<int> all) {
    if (all.isEmpty) return 'none';
    final sorted = [...all]..sort();
    return '${sorted.length}: median ${ms(sorted[sorted.length ~/ 2])}, '
        '95% ${ms(sorted[sorted.length * 95 ~/ 100])}, most ${ms(sorted.last)}';
  }

  String counts(List<int> all) => all.isEmpty
      ? 'none'
      : '${all.length}: on average '
            '${(all.reduce((a, b) => a + b) / all.length).toStringAsFixed(1)}, '
            'most ${all.reduce(math.max)}';

  for (final withBrushes in [false, true]) {
    final name = withBrushes ? 'with brushes' : 'plain';
    test('$name: a board of $strokesOnBoard strokes', () async {
      await BrushStamps.load();
      final time = FakeAsync(initialTime: DateTime(2026, 12, 24, 18));
      T inRooms<T>(T Function() body) => time.run((_) => body());

      final rooms = inRooms(() => LiveRooms(time));
      rooms.strokes.seed(
        kLiveBoard,
        drawing(strokesOnBoard, withBrushes: withBrushes),
      );
      late final LiveRoom here;
      late final List<LiveRoom> others;
      late final List<BusyPen> pens;
      inRooms(() {
        here = rooms.join(1);
        others = [rooms.join(2), rooms.join(3)];
        // Drawn here and not saved.
        here.canvas.setTool(StrokeTool.pen);
        for (var i = 0; i < 6; i++) {
          here.draw(from: ui.Offset(60, 100.0 + i * 60));
        }
        here.canvas.setViewportSize(screen);
        rooms.server.network = FakeNetwork(
          3,
          loss: 0.03,
          minDelay: const Duration(milliseconds: 40),
          maxDelay: const Duration(milliseconds: 300),
        );
      });
      final cache = InkCache();
      final painter = CanvasPainter(
        controller: here.canvas,
        cache: cache,
        devicePixelRatio: ratio,
      );
      final watch = Stopwatch();

      /// One frame, down to its pixels. Returns the microseconds.
      Future<int> frame() async {
        watch
          ..reset()
          ..start();
        final recorder = ui.PictureRecorder();
        painter.paint(ui.Canvas(recorder)..scale(ratio), screen);
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          (screen.width * ratio).round(),
          (screen.height * ratio).round(),
        );
        watch.stop();
        picture.dispose();
        image.dispose();
        return watch.elapsedMicroseconds;
      }

      final opening = <int>[];
      do {
        opening.add(await frame());
      } while (cache.isBusy);

      inRooms(() {
        pens = [
          for (final (i, other) in others.indexed)
            BusyPen(other, 40 + i, brushes: withBrushes),
        ];
      });
      final quiet = <int>[];
      final arriving = <int>[];
      final saving = <int>[];
      final paintedArriving = <int>[];
      final paintedSaving = <int>[];
      for (var i = 1; i <= seconds * 60; i++) {
        final saved = here.document.committedCount;
        final pending = here.document.pendingCount;
        inRooms(() {
          if (i % 420 == 0) others[0].canvasSession.save();
          if (i % 560 == 0) others[1].canvasSession.save();
          rooms.wait(1 / 60);
        });
        final isSave = here.document.committedCount != saved;
        final isStroke = here.document.pendingCount != pending;
        // Of the frames in which nothing happens a few are enough.
        if (!isSave && !isStroke && !cache.isBusy && i % 20 != 0) continue;
        final before = cache.paintedStrokes;
        final took = await frame();
        final painted = cache.paintedStrokes - before;
        if (isSave) {
          saving.add(took);
          paintedSaving.add(painted);
        } else if (isStroke) {
          arriving.add(took);
          paintedArriving.add(painted);
        } else {
          quiet.add(took);
        }
      }
      expect(paintedSaving, isNotEmpty);
      expect(paintedArriving.length, greaterThan(20));

      // ignore: avoid_print
      print(
        '$name, $strokesOnBoard strokes\n'
        '  opening: ${opening.length} frames, '
        '${ms(opening.reduce((a, b) => a + b))} ms\n'
        '  frames without a change, ms: ${times(quiet)}\n'
        '  frames with a stroke, ms: ${times(arriving)}\n'
        '  strokes painted for a stroke: ${counts(paintedArriving)}\n'
        '  frames with a save, ms: ${times(saving)}\n'
        '  strokes painted for a save: ${counts(paintedSaving)}',
      );
      inRooms(() {
        for (final pen in pens) {
          pen.stop();
        }
        rooms.close();
      });
      cache.dispose();
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
