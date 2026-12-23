import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _ink = Color(0xFF1E1E24);
const _paper = Color(0xFFFFFFFF);

Stroke _stroke(
  String id,
  StrokeTool tool,
  List<double> points, {
  double width = 120,
  Color color = _ink,
  int? seq,
}) => Stroke(
  id: id,
  tool: tool,
  color: color,
  width: width.clamp(1, 80),
  points: points,
  seq: seq,
);

/// Renders [controller] like the canvas does, on a view of [size] at
/// device pixel ratio 1, and returns the pixels.
Future<_Pixels> _render(
  WidgetTester tester,
  CanvasController controller, {
  Size size = const Size(270, 360),
  InkCache? cache,
}) async {
  controller.setViewportSize(size);
  final inkCache = cache ?? InkCache();
  final painter = CanvasPainter(
    controller: controller,
    cache: inkCache,
    devicePixelRatio: 1,
  );
  // As many frames as the ink needs.
  do {
    painter.paint(Canvas(ui.PictureRecorder()), size);
  } while (inkCache.isBusy);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    // The app background around the paper.
    ..drawColor(Colors.amber, BlendMode.src);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  final pixels = await tester.runAsync(() async {
    final image = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final result = _Pixels(data!, image.width);
    image.dispose();
    return result;
  });
  picture.dispose();
  if (cache == null) inkCache.dispose();
  return pixels!;
}

class _Pixels {
  _Pixels(this.data, this.width);

  final ByteData data;
  final int width;

  Color at(double x, double y) {
    final offset = (y.toInt() * width + x.toInt()) * 4;
    return Color.fromARGB(
      data.getUint8(offset + 3),
      data.getUint8(offset),
      data.getUint8(offset + 1),
      data.getUint8(offset + 2),
    );
  }
}

Matcher _closeTo(Color expected, {int tolerance = 6}) => predicate<Color>((c) {
  int ch(double v) => (v * 255).round();
  return (ch(c.r) - ch(expected.r)).abs() <= tolerance &&
      (ch(c.g) - ch(expected.g)).abs() <= tolerance &&
      (ch(c.b) - ch(expected.b)).abs() <= tolerance;
}, 'close to $expected');

void main() {
  // A 270 x 360 view shows the 1080 x 1440 canvas at a quarter of its size:
  // screen point (x, y) is logical (4x, 4y).
  final line = [80.0, 720.0, 1000.0, 720.0];

  testWidgets('the eraser removes ink but never the paper', (tester) async {
    final document = DrawingDocument()
      ..loadCommitted([_stroke('ink', StrokeTool.pen, line, seq: 1)])
      ..add(
        _stroke('erase', StrokeTool.eraser, [540, 400, 540, 1040], width: 80),
      );
    final controller = CanvasController(document: document);
    addTearDown(controller.dispose);

    final pixels = await _render(tester, controller);

    // Ink left of the erased band.
    expect(pixels.at(50, 180), _closeTo(_ink));
    // Under the eraser: white paper, not transparent and not background.
    expect(pixels.at(135, 180), _closeTo(_paper));
    // Paper the eraser crossed where there was no ink stays white too.
    expect(pixels.at(135, 120), _closeTo(_paper));
  });

  testWidgets('a saved eraser stroke also only clears ink', (tester) async {
    final document = DrawingDocument()
      ..loadCommitted([
        _stroke('ink', StrokeTool.pen, line, seq: 1),
        _stroke(
          'erase',
          StrokeTool.eraser,
          [540, 400, 540, 1040],
          width: 80,
          seq: 2,
        ),
        // A thin line drawn after the eraser, across the erased band: stays.
        _stroke(
          'after',
          StrokeTool.pen,
          [540, 600, 540, 840],
          width: 8,
          seq: 3,
        ),
      ]);
    final controller = CanvasController(document: document);
    addTearDown(controller.dispose);

    final pixels = await _render(tester, controller);

    expect(pixels.at(50, 180), _closeTo(_ink));
    // The eraser band is x 125-145 on screen; the thin line is at 135.
    expect(pixels.at(129, 180), _closeTo(_paper));
    expect(pixels.at(135, 180), _closeTo(_ink));
  });

  testWidgets('the eraser under the finger clears ink live', (tester) async {
    final document = DrawingDocument()
      ..loadCommitted([_stroke('ink', StrokeTool.pen, line, seq: 1)]);
    final controller = CanvasController(document: document)
      ..setTool(StrokeTool.eraser)
      ..setWidth(80);
    addTearDown(controller.dispose);
    controller.setViewportSize(const Size(270, 360));

    controller.strokeStart(const Offset(135, 100));
    for (var y = 110.0; y <= 260; y += 10) {
      controller.strokeUpdate(Offset(135, y));
    }

    final pixels = await _render(tester, controller);
    expect(pixels.at(50, 180), _closeTo(_ink));
    expect(pixels.at(135, 180), _closeTo(_paper));
  });

  testWidgets('marker ink is see-through', (tester) async {
    final document = DrawingDocument()
      ..add(_stroke('m', StrokeTool.marker, line, width: 80, color: _ink));
    final controller = CanvasController(document: document);
    addTearDown(controller.dispose);

    final pixels = await _render(tester, controller);
    final marker = pixels.at(135, 180);
    // Lighter than solid ink, darker than paper.
    expect(marker.r, greaterThan(_ink.r + 0.2));
    expect(marker.r, lessThan(0.9));
  });

  testWidgets('the paper keeps its place on the background', (tester) async {
    final controller = CanvasController();
    addTearDown(controller.dispose);

    // A wide view: the 3:4 paper is centered with background on both sides.
    final pixels = await _render(
      tester,
      controller,
      size: const Size(600, 360),
    );
    expect(pixels.at(10, 180), _closeTo(Colors.amber));
    expect(pixels.at(300, 180), _closeTo(_paper));
  });

  testWidgets('strokes are painted into the cache once, not per frame', (
    tester,
  ) async {
    final document = DrawingDocument()
      ..loadCommitted([
        for (var i = 0; i < 50; i++)
          _stroke(
            'c$i',
            StrokeTool.pen,
            [100.0, 20.0 * i + 10, 900.0, 20.0 * i + 10],
            width: 6,
            seq: i + 1,
          ),
      ]);
    final controller = CanvasController(document: document);
    addTearDown(controller.dispose);
    final cache = InkCache();
    addTearDown(cache.dispose);

    await _render(tester, controller, cache: cache);
    expect(cache.paintedStrokes, 50);

    // New unsaved strokes and the stroke under the finger reuse it.
    document.add(_stroke('u1', StrokeTool.pen, [10, 10, 500, 500], width: 6));
    controller
      ..strokeStart(const Offset(10, 10))
      ..strokeUpdate(const Offset(100, 100));
    await _render(tester, controller, cache: cache);
    await _render(tester, controller, cache: cache);
    expect(cache.paintedStrokes, 51);

    // Saving changes nothing in the picture.
    document.markSaved({'u1': 51});
    await _render(tester, controller, cache: cache);
    expect(cache.paintedStrokes, 51);

    // A new size does.
    await _render(tester, controller, cache: cache, size: const Size(300, 400));
    expect(cache.paintedStrokes, 102);
  });

  group('other members\' strokes', () {
    // Pink ink across the middle, and an eraser down through it.
    final ink = _stroke(
      'ink',
      StrokeTool.pen,
      line,
      color: const Color(0xFFF07C9B),
      seq: 1,
    );
    final eraser = [540.0, 400.0, 540.0, 1040.0];
    const erased = Offset(135, 180);
    const kept = Offset(60, 180);

    Future<_Pixels> renderWith(
      WidgetTester tester,
      void Function(DrawingDocument, CanvasController) setUp,
    ) async {
      final document = DrawingDocument()..loadCommitted([ink]);
      final controller = CanvasController(document: document);
      addTearDown(controller.dispose);
      setUp(document, controller);
      return _render(tester, controller);
    }

    testWidgets('a remote eraser erases just like the saved eraser', (
      tester,
    ) async {
      final saved = await renderWith(
        tester,
        (document, _) => document.addCommitted([
          _stroke('erase', StrokeTool.eraser, eraser, width: 80, seq: 2),
        ]),
      );
      final pending = await renderWith(
        tester,
        (document, _) => document.addRemote(
          _stroke('erase', StrokeTool.eraser, eraser, width: 80),
          authorId: 'u2',
        ),
      );
      final inProgress = await renderWith(
        tester,
        (_, controller) => controller.setRemoteActive([
          ActiveStroke(
            id: 'erase',
            tool: StrokeTool.eraser,
            color: const Color(0xFF000000),
            width: 80,
            points: eraser,
          ),
        ]),
      );

      for (final pixels in [saved, pending, inProgress]) {
        expect(pixels.at(erased.dx, erased.dy), _closeTo(_paper));
        expect(pixels.at(kept.dx, kept.dy), _closeTo(const Color(0xFFF07C9B)));
      }
    });

    testWidgets('remote strokes paint in arrival order with local ones', (
      tester,
    ) async {
      // Local pink, then a remote eraser, then local teal on the same spot:
      // the teal survives, the pink under the eraser does not.
      final pixels = await renderWith(tester, (document, _) {
        document
          ..add(
            _stroke('pink', StrokeTool.pen, [
              540,
              100,
              540,
              300,
            ], color: const Color(0xFFF07C9B)),
          )
          ..addRemote(
            _stroke('erase', StrokeTool.eraser, [
              540,
              100,
              540,
              600,
            ], width: 80),
            authorId: 'u2',
          )
          ..add(
            _stroke('teal', StrokeTool.pen, [
              540,
              500,
              540,
              600,
            ], color: const Color(0xFF2F7A68)),
          );
      });
      expect(pixels.at(135, 50), _closeTo(_paper));
      expect(pixels.at(135, 137), _closeTo(const Color(0xFF2F7A68)));
    });

    testWidgets('a remote stroke in progress shows over the ink', (
      tester,
    ) async {
      final pixels = await renderWith(
        tester,
        (_, controller) => controller.setRemoteActive([
          const ActiveStroke(
            id: 'live',
            tool: StrokeTool.pen,
            color: Color(0xFF2F7A68),
            width: 40,
            points: [540, 200, 540, 1200],
          ),
        ]),
      );
      expect(pixels.at(135, 100), _closeTo(const Color(0xFF2F7A68)));
      expect(pixels.at(135, 180), _closeTo(const Color(0xFF2F7A68)));
    });
  });
}
