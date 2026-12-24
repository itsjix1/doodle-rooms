import 'dart:math' as math;
import 'dart:ui' show PictureRecorder;

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/application/eyedropper.dart';
import 'package:doodle_rooms/features/canvas/domain/board_pixels.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_gestures.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/magnifier.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/eyedropper_pictures.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _white = Color(0xFFFFFFFF);
const _blue = Color(0xFF2D6BC4);
const _red = Color(0xFFDC3214);

Stroke _stroke(
  String id,
  StrokeTool tool,
  Color color,
  double width,
  List<double> points, {
  int? seq,
  int order = 1,
}) => Stroke(
  id: id,
  tool: tool,
  color: color,
  width: width,
  points: points,
  seq: seq,
  paintOrder: order,
);

/// [over] with the ink of a marker on it.
Color _marked(Color over, Color marker) => Color.lerp(over, marker, 0.45)!;

int _apart(Color a, Color b) => [
  (a.r - b.r).abs(),
  (a.g - b.g).abs(),
  (a.b - b.b).abs(),
].map((d) => (d * 255).round()).reduce(math.max);

/// A picture of one colour, for tests of the eyedropper alone.
BoardPixels _plain(CanvasController c, Color color) {
  final size = c.viewport.size;
  final pixels = Uint8List(size.width.ceil() * size.height.ceil() * 4);
  for (var i = 0; i < pixels.length; i += 4) {
    pixels[i] = (color.r * 255).round();
    pixels[i + 1] = (color.g * 255).round();
    pixels[i + 2] = (color.b * 255).round();
    pixels[i + 3] = 255;
  }
  return BoardPixels(
    rgba: pixels,
    width: size.width.ceil(),
    height: size.height.ceil(),
    pixelRatio: 1,
    viewport: c.viewport,
  );
}

class _Heard implements LocalStrokeListener {
  int count = 0;
  @override
  void localStrokeStarted(ActiveStroke stroke) => count++;
  @override
  void localStrokePointsAdded(ActiveStroke stroke) => count++;
  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) => count++;
  @override
  void localStrokeCancelled(String id) => count++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('picking', () {
    late CanvasController c;
    late _Heard heard;

    setUp(() {
      heard = _Heard();
      c = CanvasController()
        ..setViewportSize(const Size(270, 360))
        ..strokeListener = heard;
    });
    tearDown(() => c.dispose());

    void lift(Color color) {
      c.eyedropper.show(_plain(c, color));
      c
        ..strokeStart(const Offset(100, 100))
        ..strokeUpdate(const Offset(120, 130))
        ..strokeEnd();
    }

    test('goes back to what was in use before', () {
      for (final (before, after) in [
        ([StrokeTool.pen], StrokeTool.pen),
        ([StrokeTool.marker], StrokeTool.marker),
        ([StrokeTool.marker, StrokeTool.eraser], StrokeTool.marker),
        ([StrokeTool.pen, StrokeTool.eraser], StrokeTool.pen),
      ]) {
        c.setColor(const Color(0xFF123456));
        before.forEach(c.setTool);
        c.toggleEyedropper();
        expect(c.eyedropper.isActive, isTrue);
        lift(_blue);
        expect(c.eyedropper.isActive, isFalse);
        expect((c.color, c.tool), (_blue, after));
      }
      expect(c.document.strokes, isEmpty);
      expect(c.document.canUndo, isFalse);
      expect(heard.count, 0);
    });

    test('keeps the brush and the shape', () {
      c
        ..setBrush('brush_dip')
        ..setShape(CanvasShape.circle)
        ..toggleEyedropper();
      lift(_red);
      expect(
        (c.brush, c.shape, c.color),
        ('brush_dip', CanvasShape.circle, _red),
      );
    });

    test('the next line is drawn as always', () {
      c.toggleEyedropper();
      lift(_red);
      c
        ..strokeStart(const Offset(50, 50))
        ..strokeUpdate(const Offset(90, 90))
        ..strokeEnd();
      expect(c.document.strokes.single.color, _red);
    });

    test('ends without a colour', () {
      final color = c.color;
      for (final end in <void Function()>[
        c.toggleEyedropper,
        c.strokeCancel,
        c.cancelActiveStroke,
        () => c.setTool(StrokeTool.marker),
        () => c.setTool(StrokeTool.marker),
        () => c.setShape(CanvasShape.line),
        () => c.setBrush(null),
        () => c.drawingEnabled = false,
      ]) {
        c
          ..drawingEnabled = true
          ..toggleEyedropper();
        c.eyedropper.show(_plain(c, _red));
        c.strokeStart(const Offset(100, 100));
        expect(c.eyedropper.color, _red);
        end();
        expect(c.eyedropper.isActive, isFalse);
        expect(c.eyedropper.position, isNull);
        c
          ..strokeUpdate(const Offset(120, 130))
          ..strokeEnd();
        expect(c.color, color);
        expect(c.document.strokes, isEmpty);
      }
      expect(heard.count, 0);
    });

    test('not while there is nothing to draw on', () {
      c
        ..drawingEnabled = false
        ..toggleEyedropper();
      expect(c.eyedropper.isActive, isFalse);
    });

    test('a second finger ends it and zooms, however late', () {
      c.toggleEyedropper();
      c.eyedropper.show(_plain(c, _red));
      final color = c.color;
      CanvasGestureTracker(c)
        ..pointerDown(1, const Offset(60, 60))
        ..pointerMove(1, const Offset(150, 150))
        ..pointerDown(
          2,
          const Offset(100, 250),
          timestamp: const Duration(seconds: 2),
        )
        ..pointerMove(2, const Offset(100, 330))
        ..pointerUp(2)
        ..pointerUp(1);
      expect(c.eyedropper.isActive, isFalse);
      expect(c.viewport.zoom, greaterThan(1));
      expect(c.color, color);
      expect(c.document.strokes, isEmpty);
    });

    test('a finger that lifts too early gets its colour when it is known', () {
      c
        ..toggleEyedropper()
        ..strokeStart(const Offset(100, 100))
        ..strokeEnd();
      expect(c.eyedropper.isActive, isTrue);
      c.eyedropper.show(_plain(c, _red));
      expect((c.eyedropper.isActive, c.color), (false, _red));
    });

    test('a line in progress is finished first', () {
      c
        ..strokeStart(const Offset(50, 50))
        ..strokeUpdate(const Offset(90, 90))
        ..toggleEyedropper();
      expect(c.document.strokes, hasLength(1));
      c.eyedropper.show(_plain(c, _red));
      // The finger that drew it does not pick anything.
      c
        ..strokeUpdate(const Offset(95, 95))
        ..strokeEnd();
      expect(c.eyedropper.isActive, isTrue);
      expect(c.document.strokes, hasLength(1));
    });

    test('next to the paper, the nearest colour of it', () {
      c.setViewportSize(const Size(270, 360), inset: 20);
      final pixels = _plain(c, _blue);
      for (final at in const [
        Offset(-50, -50),
        Offset(0, 180),
        Offset(500, 500),
      ]) {
        expect(pixels.colorAt(at), _blue);
      }
      expect(pixels.colorOf(0, 0), isNull);
    });
  });

  test('the magnifier is always in view and never under the finger', () {
    for (final size in const [Size(336, 300), Size(360, 520), Size(800, 500)]) {
      for (var x = 0.0; x <= size.width; x += 4) {
        for (var y = 0.0; y <= size.height; y += 4) {
          final finger = Offset(x, y);
          final center = magnifierCenter(finger, size);
          expect(
            center.dx - kMagnifierRadius >= 0 &&
                center.dx + kMagnifierRadius <= size.width &&
                center.dy - kMagnifierRadius >= 0 &&
                center.dy + kMagnifierRadius <= size.height,
            isTrue,
            reason: '$finger on $size',
          );
          expect(
            (center - finger).distance,
            greaterThan(kMagnifierRadius + 20),
            reason: '$finger on $size',
          );
        }
      }
      // Above, where there is room.
      final middle = Offset(size.width / 2, size.height - 20);
      final center = magnifierCenter(middle, size);
      expect(center.dx, middle.dx);
      expect(center.dy, lessThan(middle.dy));
    }
  });

  group('the colour', () {
    /// Lines of all kinds: saved, not saved, of others, and in progress.
    CanvasController drawing() {
      final document = DrawingDocument()
        ..loadCommitted([
          _stroke('a', StrokeTool.pen, _blue, 60, [
            100, 200, 980, 200, //
          ], seq: 1),
          _stroke(
            'b',
            StrokeTool.marker,
            _red,
            80,
            [
              300, 100, 300, 1300, //
            ],
            seq: 2,
            order: 2,
          ),
          _stroke(
            'c',
            StrokeTool.eraser,
            _white,
            60,
            [
              600, 100, 600, 500, //
            ],
            seq: 3,
            order: 3,
          ),
        ])
        ..addRemote(
          _stroke('d', StrokeTool.pen, _red, 50, [
            100, 700, 500, 700, //
          ], order: 4),
          authorId: 'u2',
        );
      final c = CanvasController(document: document);
      document.addLine([
        Stroke(
          id: 'e',
          tool: StrokeTool.pen,
          color: const Color(0xFF0A7B3E),
          width: 40,
          points: const [700, 900, 900, 900, 900, 1200, 700, 1200],
          shape: true,
        ),
      ]);
      c.setRemoteActive(const [
        ActiveStroke(
          id: 'f',
          tool: StrokeTool.pen,
          color: Color(0xFFB9AEF5),
          width: 44,
          points: [500, 1000, 640, 1000],
        ),
      ]);
      return c;
    }

    final spots = <(String, Offset, Color)>[
      ('a plain line', const Offset(800, 200), _blue),
      ('marker on paper', const Offset(300, 1200), _marked(_white, _red)),
      ('marker over a line', const Offset(300, 200), _marked(_blue, _red)),
      ('erased', const Offset(600, 200), _white),
      ('paper', const Offset(800, 500), _white),
      ('somebody else', const Offset(150, 700), _red),
      ('not saved, a shape', const Offset(800, 900), const Color(0xFF0A7B3E)),
      ('its corner', const Offset(900, 900), const Color(0xFF0A7B3E)),
      ('being drawn', const Offset(560, 1000), const Color(0xFFB9AEF5)),
    ];

    Future<BoardPixels> pictureOf(
      CanvasController c,
      double pixelRatio,
      InkCache cache,
    ) async {
      // There are no frames here in which it would go on.
      do {
        CanvasPainter(
          controller: c,
          cache: cache,
          devicePixelRatio: pixelRatio,
        ).paint(Canvas(PictureRecorder()), c.viewport.size);
      } while (cache.isBusy);
      if (!c.eyedropper.isActive) c.toggleEyedropper();
      final pictures = EyedropperPictures(
        controller: c,
        cache: cache,
        pixelRatio: pixelRatio,
        paperColor: _white,
      );
      while (c.eyedropper.pixels == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final pixels = c.eyedropper.pixels!;
      pictures.dispose();
      return pixels;
    }

    for (final zoom in [1.0, 1.04, 2.3, 5.0]) {
      for (final pixelRatio in [1.0, 2.625, 3.0]) {
        test('is exact at zoom $zoom on a x$pixelRatio screen', () async {
          final c = drawing()..setViewportSize(const Size(336, 470), inset: 12);
          for (final (what, spot, color) in spots) {
            if (zoom > 1) {
              // Brings the spot into view.
              c.zoomBy(1 / c.viewport.zoom, Offset.zero);
              c.zoomBy(zoom, c.viewport.toScreen(spot));
            }
            final cache = InkCache();
            await pictureOf(c, pixelRatio, cache);
            final at = c.viewport.toScreen(spot);
            expect((Offset.zero & c.viewport.size).contains(at), isTrue);
            c.strokeStart(at);
            expect(
              _apart(c.eyedropper.color!, color),
              lessThanOrEqualTo(what.startsWith('marker') ? 1 : 0),
              reason: '$what: ${c.eyedropper.color}, not $color',
            );
            final shown = c.eyedropper.color;
            c.strokeEnd();
            expect(c.color, shown);
            cache.dispose();
          }
          c.dispose();
        });
      }
    }

    test('of an avatar is on its own paper', () async {
      const paper = Color(0xFFFFE3A8);
      final c = CanvasController(canvasSize: const Size(512, 512))
        ..setViewportSize(const Size(300, 400))
        ..toggleEyedropper();
      final cache = InkCache();
      final pictures = EyedropperPictures(
        controller: c,
        cache: cache,
        pixelRatio: 2,
        paperColor: paper,
      );
      while (c.eyedropper.pixels == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(c.eyedropper.pixels!.colorAt(const Offset(150, 200)), paper);
      pictures.dispose();
      cache.dispose();
      c.dispose();
    });
  });

  group('on a full board', () {
    /// 5,000 strokes, some of them with brushes.
    CanvasController full() {
      final random = math.Random(5);
      double x() => 40 + random.nextInt(1000).toDouble();
      double y() => 40 + random.nextInt(1360).toDouble();
      return CanvasController(
        document: DrawingDocument()
          ..loadCommitted([
            for (var i = 0; i < 5000; i++)
              Stroke(
                id: 's$i',
                tool: StrokeTool.values[i % 5 == 0 ? 1 : 0],
                color: Color(0xFF000000 | random.nextInt(0xFFFFFF)),
                width: 6 + random.nextInt(20).toDouble(),
                points: [
                  for (var n = 0; n < 12; n++) ...[x(), y()],
                ],
                brush: i % 50 == 1 ? StrokeBrush.values.first.id : null,
                seq: i + 1,
                paintOrder: i + 1,
              ),
          ]),
      );
    }

    testWidgets('moving the finger paints nothing but the magnifier', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 1600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final c = full();
      await tester.pumpWidget(
        MaterialApp(
          home: DrawingCanvas(controller: c, semanticLabel: 'canvas'),
        ),
      );
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<CanvasPainter>()
          .single;
      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 2000 && !done(); i++) {
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        expect(done(), isTrue);
      }

      await settle(() => !painter.cache.isBusy);
      c.toggleEyedropper();
      await settle(() => c.eyedropper.pixels != null);
      await tester.pump(const Duration(seconds: 1));

      final strokes = painter.cache.paintedStrokes;
      final pictures = EyedropperPictures.taken;
      var repaints = 0;
      void count() => repaints++;
      Listenable.merge([c, c.paintSignal, painter.cache]).addListener(count);
      final finger = await tester.startGesture(const Offset(100, 200));
      final colors = <Color>{};
      final watch = Stopwatch()..start();
      for (var i = 0; i < 600; i++) {
        await finger.moveTo(
          Offset(180 + 140 * math.sin(i / 23), 260 + 180 * math.cos(i / 31)),
        );
        await tester.pump(const Duration(milliseconds: 8));
        colors.add(c.eyedropper.color!);
      }
      watch.stop();
      debugPrint(
        'eyedropper: ${watch.elapsedMicroseconds ~/ 600} us a movement',
      );
      expect(colors.length, greaterThan(50));
      expect(painter.cache.paintedStrokes, strokes);
      expect(EyedropperPictures.taken, pictures);
      expect(repaints, 0);
      await finger.up();
      expect(c.eyedropper.isActive, isFalse);
      expect(c.document.unsaved, isEmpty);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });

    testWidgets('others who draw cost a few pictures a second', (tester) async {
      final c = CanvasController();
      await tester.pumpWidget(
        MaterialApp(
          home: DrawingCanvas(controller: c, semanticLabel: 'canvas'),
        ),
      );
      c.toggleEyedropper();
      final before = EyedropperPictures.taken;
      final points = <double>[100, 100];
      for (var i = 0; i < 120; i++) {
        points.addAll([100.0 + i * 5, 100.0 + i * 8]);
        c.setRemoteActive([
          ActiveStroke(
            id: 'x',
            tool: StrokeTool.pen,
            color: _red,
            width: 60,
            points: List.of(points),
          ),
        ]);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
      expect(EyedropperPictures.taken - before, inInclusiveRange(4, 9));
      // The last one has all of it.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
      }
      final at = c.viewport.toScreen(const Offset(690, 1044));
      expect(c.eyedropper.pixels!.colorAt(at), _red);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });

    test('pictures stop with the eyedropper', () async {
      final c = CanvasController()..setViewportSize(const Size(100, 100));
      final eyedropper = Eyedropper(onPicked: (_) {}, onActiveChanged: () {})
        ..show(_plain(c, _red));
      expect(eyedropper.pixels, isNull);
      eyedropper
        ..fingerDown(Offset.zero)
        ..fingerUp();
      expect(eyedropper.position, isNull);
      eyedropper.dispose();
      c.dispose();
    });
  });
}
