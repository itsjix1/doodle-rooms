import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/presentation/brush_preview.dart';
import 'package:doodle_rooms/features/canvas/presentation/paper_drawing.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_geometry.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_line.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_marks.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_stamps.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_frame.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_renderer.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_geometry.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_painting.dart';
import 'package:doodle_rooms/features/scrapbook/rendering/scrapbook_export.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/ink_pixels.dart';

const _ink = Color(0xFF1E1E24);
const _pink = Color(0xFFF07C9B);
const _following = [
  StrokeBrush.dip,
  StrokeBrush.pencil,
  StrokeBrush.dipSoft,
  StrokeBrush.spray,
];

List<double> _wave(double x, double y, double length, {double step = 12}) => [
  for (var i = 0; i * step <= length; i++) ...[
    x + i * step,
    ((y + 60 * math.sin(i * step / 90)) * 10).round() / 10,
  ],
];

/// A line [length] long, to and fro over the canvas.
List<double> _long(double length, {double top = 60}) => [
  for (var i = 0; i * 900 < length; i++) ...[
    i.isEven ? 90.0 : 990.0,
    top + i * 1300 * 900 / length,
  ],
];

Stroke _stroke(
  StrokeBrush? brush,
  List<double> points, {
  String id = 's',
  double width = 20,
  Color color = _ink,
  int? seq,
  StrokeTool tool = StrokeTool.pen,
}) => Stroke(
  id: id,
  tool: tool,
  color: color,
  width: width,
  points: points,
  brush: brush?.id,
  seq: seq,
);

Future<InkPixels> _onPaper(void Function(ui.Canvas canvas) paint) =>
    InkPixels.of(const Size(540, 720), (canvas) => paint(canvas..scale(0.5)));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await BrushStamps.load();
  });

  group('numbers that are the same everywhere', () {
    test('random numbers on 32 bits', () {
      final seed = BrushRandom.seedOf(-12.3, 5.5);
      const expected = [
        0.7026369154918939,
        0.23362250090576708,
        0.5486310862470418,
        0.046379714738577604,
        0.2760968399234116,
        0.9600674593821168,
      ];
      for (final (i, value) in expected.indexed) {
        expect(BrushRandom.at(seed, i), value);
      }
    });

    test('the stamps', () {
      for (final (stamp, hash) in const [
        (BrushStamp.spray, 801610006),
        (BrushStamp.pencil, 1584958499),
      ]) {
        var got = 0;
        for (final alpha in stamp.alphas()) {
          got = (got * 31 + (alpha * 255).round()) & 0xFFFFFFFF;
        }
        expect(got, hash, reason: stamp.name);
      }
    });

    test('where the stamps of a line are', () {
      const points = [-12.3, 5.5, 60.1, 90.7, 300.4, 80.2, 310.0, 400.0];
      for (final (brush, count, stamps) in const [
        (
          StampBrush.spray,
          216,
          [
            (0, -12.8967, 5.6089, 47.6000, 0.6000),
            (1, -10.9130, 8.5978, 47.6000, 0.6000),
            (108, 259.9472, 110.9496, 47.6000, 0.6000),
            (215, 309.1303, 399.1654, 47.6000, 0.6000),
          ],
        ),
        (
          StampBrush.pencil,
          240,
          [
            (0, -13.3442, 5.6906, 12.1072, 0.2544),
            (1, -11.4781, 9.1640, 12.1072, 0.2544),
            (120, 260.6854, 110.2262, 32.2000, 0.6000),
            (239, 311.5947, 400.0847, 12.1072, 0.2544),
          ],
        ),
      ]) {
        final line = BrushLine(brush.stepOf(28))..update(points);
        final trail = StampTrail(
          brush: brush,
          image: BrushStamps.of(brush.stamp)!,
          width: 28,
          color: _ink,
          seed: BrushRandom.seedOf(points[0], points[1]),
        )..add(line, const BrushThinning(0), 0, line.count, complete: true);
        expect(trail.count, count);
        for (final (index, x, y, size, alpha) in stamps) {
          final got = trail.stampAt(index);
          expect(got.x, closeTo(x, 0.001));
          expect(got.y, closeTo(y, 0.001));
          expect(got.size, closeTo(size, 0.001));
          expect(got.alpha, closeTo(alpha, 0.003));
        }
      }
    });
  });

  group('a long line', () {
    test('has at most 3000 stamps, whatever its length', () {
      for (final brush in StampBrush.values) {
        for (final length in [1000.0, 2500.0, 9000.0, 80000.0, 3600000.0]) {
          final thinning = BrushThinning.of(length, 0.5, StampBrush.most);
          final marks = length / 0.5 / thinning.stride;
          var kept = 0;
          for (var i = 0; i <= marks; i++) {
            if (thinning.keeps(i)) kept++;
          }
          expect(kept, lessThanOrEqualTo(StampBrush.most), reason: brush.name);
          expect(kept, greaterThan(math.min(marks, StampBrush.most) * 0.88));
        }
      }
    });

    test('loses stamps but never moves one', () {
      Set<int> kept(int level) {
        final thinning = BrushThinning(level);
        return {
          for (var i = 0; i * thinning.stride < 4096; i++)
            if (thinning.keeps(i)) i * thinning.stride,
        };
      }

      for (var level = 0; level < 40; level++) {
        final more = kept(level);
        final fewer = kept(level + 1);
        expect(more.containsAll(fewer), isTrue, reason: '$level');
        expect(fewer.length / more.length, closeTo(0.917, 0.02));
      }
    });

    test('and is prepared quickly', () {
      final points = [
        for (var i = 0; i < 2000; i++) ...[i.isEven ? 0.0 : 1080.0, i * 0.7],
      ];
      final time = Stopwatch()..start();
      for (final brush in StrokeBrush.values) {
        StrokeInk(_stroke(brush, points, width: 1));
      }
      expect(time.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });

  group('one function paints a stroke', () {
    test('plain lines, markers, the eraser and stars as before', () async {
      final points = _wave(100, 300, 700);
      Future<InkPixels> layer(void Function(ui.Canvas canvas) paint) =>
          _onPaper((canvas) {
            canvas
              ..saveLayer(null, Paint())
              ..drawRect(
                const Rect.fromLTWH(0, 260, 600, 60),
                Paint()..color = _pink,
              );
            paint(canvas);
            canvas.restore();
          });
      for (final tool in StrokeTool.values) {
        final stroke = _stroke(null, points, tool: tool);
        final expected = await layer(
          (canvas) => canvas.drawPath(
            strokeOutlinePath(points, 20),
            strokePaint(tool, _ink),
          ),
        );
        final got = await layer((canvas) => paintStroke(canvas, stroke));
        expect(got.bytes, expected.bytes, reason: tool.name);
      }
      final stars = await layer(
        (canvas) => canvas.drawPath(
          starsPath(points, 20),
          strokePaint(StrokeTool.pen, _ink),
        ),
      );
      final got = await layer(
        (canvas) => paintStroke(canvas, _stroke(StrokeBrush.stars, points)),
      );
      expect(got.bytes, stars.bytes);
    });

    test('the same after saving and reading it', () async {
      for (final brush in _following) {
        final stroke = _stroke(brush, _wave(100, 300, 700), width: 8.3);
        final read = Stroke.fromJson({
          ...jsonDecode(jsonEncode(stroke.toJson())) as Map<String, dynamic>,
          'seq': 3,
        });
        final (a, b) = (
          await _onPaper((canvas) => paintStroke(canvas, stroke)),
          await _onPaper((canvas) => paintStroke(canvas, read)),
        );
        expect(a.bytes, b.bytes, reason: brush.name);
      }
    });

    test('dots, very short lines and repeated points leave ink', () async {
      for (final brush in StrokeBrush.values) {
        final dot = await _onPaper(
          (canvas) =>
              paintStroke(canvas, _stroke(brush, [500, 500], width: 40)),
        );
        expect(dot.ink, greaterThan(60), reason: brush.name);
        for (final points in [
          [500.0, 500.0, 500.0, 500.0],
          [500.0, 500.0, 500.1, 500.0],
          for (final length in [2.0, 8.0, 15.0, 30.0, 45.0])
            [500.0, 500.0, 500.0 + length, 500.0],
          [500.0, 500.0, 500.0, 500.0, 530.0, 500.0, 530.0, 500.0],
        ]) {
          final line = await _onPaper(
            (canvas) => paintStroke(canvas, _stroke(brush, points, width: 40)),
          );
          expect(
            line.ink,
            greaterThan(dot.ink * 0.45),
            reason: '${brush.name} $points',
          );
        }
      }
    });

    test('ink stays within the bounds of the stroke', () async {
      for (final brush in StrokeBrush.values) {
        final stroke = _stroke(brush, _wave(300, 500, 400), width: 60);
        final outside = await _onPaper((canvas) {
          canvas.clipRect(strokeBounds(stroke), clipOp: ui.ClipOp.difference);
          paintStroke(canvas, stroke);
        });
        expect(outside.ink, 0, reason: brush.name);
      }
    });
  });

  group('without the stamps', () {
    tearDown(BrushStamps.load);

    test('a line is plain, and right once they are there', () async {
      final stroke = _stroke(StrokeBrush.pencil, _wave(100, 300, 700), seq: 1);
      final screen = InkScreen(
        CanvasController(document: DrawingDocument()..loadCommitted([stroke])),
      );
      addTearDown(screen.dispose);
      final right = (await screen.settle()).$1;

      BrushStamps.reset();
      final plain = await _onPaper(
        (canvas) => paintStroke(canvas, _stroke(null, stroke.points)),
      );
      final makeshift = await _onPaper((canvas) => paintStroke(canvas, stroke));
      expect(makeshift.bytes, plain.bytes);

      final late = InkScreen(
        CanvasController(document: DrawingDocument()..loadCommitted([stroke])),
      );
      addTearDown(late.dispose);
      expect((await late.frame()).ink, greaterThan(0));
      // Seeing the stroke made it ask for them.
      await BrushStamps.load();
      expect(BrushStamps.ready.value, isTrue);
      expect((await late.settle()).$1.bytes, right.bytes);
    });
  });

  group('when the finger lifts', () {
    for (final brush in _following) {
      for (final (count, width, zoom) in const [
        (60, 20.0, 1.0),
        (900, 8.0, 1.0),
        (300, 28.0, 3.0),
      ]) {
        test('${brush.name} stays, $count points at zoom $zoom', () async {
          final controller = CanvasController()
            ..setBrush(brush.id)
            ..setWidth(width);
          final screen = InkScreen(controller);
          addTearDown(screen.dispose);
          if (zoom > 1) controller.zoomBy(zoom, const Offset(135, 180));
          Offset at(int i) => Offset(
            135 + 110 * math.cos(i / 41) * math.cos(i / 300),
            180 + 140 * math.sin(i / 29),
          );
          controller.strokeStart(at(0));
          for (var i = 1; i < count; i++) {
            controller.strokeUpdate(at(i));
            if (i % 20 == 0) await screen.frame();
          }
          final before = await screen.frame();
          controller.strokeEnd();
          final after = await screen.frame();
          expect(screen.cache.isBusy, isFalse);

          final stroke = controller.document.unsaved.single;
          final end = controller.viewport.toScreen(
            stroke.pointAt(stroke.pointCount - 1),
          );
          // The thin end (7 widths), and the bit that comes with the lift.
          final reach = math.max(24.0, width * 8 * controller.viewport.scale);
          if (StampBrush.of(brush) != null) {
            expect(
              before.differenceTo(after, except: end, radius: reach),
              lessThanOrEqualTo(2),
            );
          } else {
            // A few pixels at edges where the line crosses itself.
            expect(
              before.shareDifferent(
                after,
                by: 24,
                among: (at) => (at - end).distance > reach,
              ),
              lessThan(0.001),
            );
          }
        });
      }
    }

    test('a long line looks the same as if it was one piece', () async {
      for (final (tool, brush, width) in [
        (StrokeTool.pen, null, 2.0),
        (StrokeTool.pen, null, 24.0),
        (StrokeTool.marker, null, 24.0),
        (StrokeTool.pen, StrokeBrush.stars, 12.0),
      ]) {
        final controller = CanvasController();
        brush == null
            ? controller.setTool(tool)
            : controller.setBrush(brush.id);
        controller.setWidth(width);
        final screen = InkScreen(controller);
        addTearDown(screen.dispose);
        controller.strokeStart(const Offset(135, 60));
        for (var i = 1; i < 2500; i++) {
          controller.strokeUpdate(
            Offset(135 + 100 * math.sin(i / 40), 180 + 130 * math.cos(i / 57)),
          );
          if (i % 100 == 0) await screen.frame();
        }
        final live = controller.activeStroke!;
        expect(live.points.length ~/ 2, greaterThan(1500));
        final viewport = controller.viewport;
        Future<InkPixels> once(Path path) => InkPixels.of(
          screen.size,
          (canvas) => canvas
            ..clipRect(viewport.canvasRect)
            ..translate(viewport.canvasRect.left, viewport.canvasRect.top)
            ..scale(viewport.scale)
            ..drawPath(path, strokePaint(tool, live.color)),
        );
        double apart(InkPixels a, InkPixels b, int by) => a.shareDifferent(
          b,
          by: by,
          among: (at) => viewport.canvasRect.deflate(3).contains(at),
        );
        final whole = await once(
          brush == null
              ? strokeOutlinePath(live.points, live.width, complete: false)
              : starsPath(live.points, live.width),
        );
        final inPieces = await screen.frame();
        final reason = '${tool.name} $brush $width';
        // A thick line has few corners, and they are elsewhere in a stretch: a
        // shade at some edges. Nothing that is missing, double or cut.
        expect(apart(whole, inPieces, 24), lessThan(0.005), reason: reason);
        expect(apart(whole, inPieces, 100), lessThan(0.0002), reason: reason);
      }
    });

    test('other members see the same line while it is drawn', () async {
      for (final brush in _following) {
        final mine = CanvasController()
          ..setBrush(brush.id)
          ..setWidth(20);
        final theirs = CanvasController();
        final (a, b) = (InkScreen(mine), InkScreen(theirs));
        addTearDown(a.dispose);
        addTearDown(b.dispose);
        mine.strokeStart(const Offset(30, 100));
        for (var i = 1; i < 200; i++) {
          mine.strokeUpdate(Offset(30 + i * 1.0, 100 + 50 * math.sin(i / 9)));
          if (i % 50 == 0) await a.frame();
        }
        // All at once here.
        final live = mine.activeStroke!;
        theirs.setRemoteActive([live]);
        final (left, right) = (await a.frame(), await b.frame());
        expect(left.differenceTo(right), lessThan(40), reason: brush.name);
        expect(left.shareDifferent(right, by: 4), lessThan(0.002));
      }
    });
  });

  group('the cache', () {
    InkBudget tight() => InkBudget(pixels: 20000);

    List<Stroke> heavy(int count) => [
      for (var i = 0; i < count; i++)
        _stroke(
          _following[i % 4],
          _long(4000 + i * 100, top: 40.0 + i),
          id: 'h$i',
          color: i.isEven ? _ink : _pink,
          seq: i + 1,
        ),
    ];

    test('paints a heavy drawing in many frames, to the same end', () async {
      for (final zoom in [1.0, 3.0]) {
        InkPixels? once;
        for (final budget in [InkBudget.unlimited, tight]) {
          final controller = CanvasController(
            document: DrawingDocument()..loadCommitted(heavy(8)),
          );
          final screen = InkScreen(controller, budget: budget);
          addTearDown(screen.dispose);
          if (zoom > 1) controller.zoomBy(zoom, const Offset(135, 180));
          final (pixels, frames) = await screen.settle();
          if (once == null) {
            expect(frames, 1);
            once = pixels;
          } else {
            expect(frames, greaterThan(8));
            expect(pixels.differenceTo(once), lessThanOrEqualTo(3));
          }
        }
      }
    });

    test('shows a finished stroke at once while it is busy', () async {
      final document = DrawingDocument()..loadCommitted(heavy(8));
      final screen = InkScreen(
        CanvasController(document: document),
        budget: tight,
      );
      addTearDown(screen.dispose);
      await screen.frame();
      expect(screen.cache.isBusy, isTrue);
      final before = await screen.frame();
      document.add(
        _stroke(null, [100, 1400, 900, 1400], id: 'mine', width: 60),
      );
      final after = await screen.frame();
      expect(screen.cache.isBusy, isTrue);
      expect(after.ink - before.ink, greaterThan(2000));
      final (done, _) = await screen.settle();
      expect(document.pendingCount, 1);
      expect(done.ink, greaterThan(after.ink));
    });

    test(
      'saving paints nothing, undo goes back without starting over',
      () async {
        final document = DrawingDocument()..loadCommitted(heavy(8));
        final screen = InkScreen(CanvasController(document: document));
        addTearDown(screen.dispose);
        await screen.settle();
        final cache = screen.cache;
        expect(cache.paintedStrokes, 8);
        for (final id in ['a', 'b']) {
          document.add(
            _stroke(StrokeBrush.spray, _long(5000), id: id, width: 40),
          );
          await screen.settle();
        }
        expect(cache.paintedStrokes, 10);
        final both = await screen.frame();
        document.undo();
        final one = (await screen.settle()).$1;
        // Goes on from an image a few strokes back.
        expect(cache.paintedStrokes, lessThanOrEqualTo(11));
        expect(one.ink, lessThan(both.ink));
        document.redo();
        expect((await screen.settle()).$1.bytes, both.bytes);
        final painted = cache.paintedStrokes;
        expect(painted, lessThanOrEqualTo(12));
        document.markSaved({'a': 20, 'b': 21});
        expect((await screen.settle()).$1.bytes, both.bytes);
        expect(cache.paintedStrokes, painted);
      },
    );

    test('keeps what is shown while it paints another order', () async {
      final document = DrawingDocument()..loadCommitted(heavy(8));
      final screen = InkScreen(
        CanvasController(document: document),
        budget: tight,
      );
      addTearDown(screen.dispose);
      final full = (await screen.settle()).$1;
      // One that was saved before the others arrives late.
      document.addCommitted([
        _stroke(null, [100, 100, 900, 100], id: 'late', seq: 0),
      ]);
      final during = await screen.frame();
      expect(screen.cache.isBusy, isTrue);
      expect(during.bytes, full.bytes);
      expect((await screen.settle()).$1.ink, greaterThan(full.ink));
    });
  });

  group('exports and other pictures', () {
    test('an export looks like the canvas, light or heavy', () async {
      for (final strokes in [
        [for (final brush in _following) _stroke(brush, _wave(100, 300, 700))],
        [
          for (final brush in _following)
            _stroke(brush, _long(12000), id: brush.id, width: 40),
        ],
      ]) {
        final png = await renderScrapbookPng(
          strokes: strokes,
          items: const [],
          loadImage: (_, _) async => null,
          scale: 0.5,
        );
        final codec = await ui.instantiateImageCodec(png);
        final export = await InkPixels.ofImage(
          (await codec.getNextFrame()).image,
        );
        final direct = await _onPaper((canvas) {
          canvas.saveLayer(null, Paint());
          for (final stroke in strokes) {
            paintStroke(canvas, stroke);
          }
          canvas.restore();
        });
        expect(export.differenceTo(direct), lessThanOrEqualTo(3));
      }
      expect(
        isHeavyInk([_stroke(StrokeBrush.spray, _long(12000), width: 40)], 0.5),
        isTrue,
      );
    });

    test('plain drawings are never heavy', () {
      final plain = _stroke(null, _long(20000), width: 80);
      expect(isHeavyInk(List.filled(20000, plain), 3), isFalse);
    });

    test('an image nobody wants any more is given up', () async {
      final strokes = [
        for (var i = 0; i < 20; i++)
          _stroke(StrokeBrush.spray, _long(12000), id: '$i', width: 40),
      ];
      var asked = 0;
      final image = await renderInk(
        strokes,
        InkFrame(CanvasSpace.bounds, 0.5),
        isWanted: () => ++asked < 3,
      );
      expect(image, isNull);
      expect(asked, 3);
    });

    testWidgets('a heavy drawing appears on its paper, sharper when zoomed', (
      tester,
    ) async {
      final strokes = [
        for (var i = 0; i < 4; i++)
          _stroke(
            StrokeBrush.pencil,
            _long(12000, top: 50.0 + 40 * i),
            id: '$i',
            width: 40,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 324,
              height: 424,
              child: ZoomablePaper(strokes: strokes, label: 'x'),
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      Future<void> wait() async {
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      await wait();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      Future<InkPixels> look() async {
        final box = tester.renderObject<RenderRepaintBoundary>(
          find
              .descendant(
                of: find.byType(PaperDrawing),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        return (await tester.runAsync(
          () async => InkPixels.ofImage(await box.toImage(pixelRatio: 4)),
        ))!;
      }

      final whole = await look();
      expect(whole.ink, greaterThan(1000));
      tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value = Matrix4.identity()
        ..scaleByDouble(4, 4, 1, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await wait();
      final sharp = await look();
      // Only the part that is on screen is painted again.
      final side = sharp.width / 4 + 8;
      bool visible(Offset at) => at.dx < side && at.dy < side * 4 / 3 + 8;
      expect(
        whole.shareDifferent(sharp, by: 8, among: visible) * 16,
        greaterThan(0.005),
      );
      expect(
        whole.shareDifferent(sharp, by: 8, among: (at) => !visible(at)),
        0,
      );
      expect(sharp.ink / whole.ink, closeTo(1, 0.1));
    });

    testWidgets('previews show every brush as it draws', (tester) async {
      final pictures = <String?, InkPixels>{};
      for (final brush in [null, ...StrokeBrush.values]) {
        await tester.pumpWidget(
          Center(
            child: RepaintBoundary(child: BrushPreview(brush: brush?.id)),
          ),
        );
        final box = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).last,
        );
        pictures[brush?.id] = (await tester.runAsync(
          () async => InkPixels.ofImage(await box.toImage(pixelRatio: 3)),
        ))!;
      }
      final all = pictures.values.toList();
      for (var i = 0; i < all.length; i++) {
        for (var j = 0; j < i; j++) {
          expect(all[i].bytes, isNot(all[j].bytes), reason: '$i $j');
        }
      }
    });
  });
}
