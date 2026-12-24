import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_gestures.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_geometry.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_painting.dart';
import 'package:doodle_rooms/features/challenge/data/challenge_repository.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/data/post_thumbnails.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/rendering/scrapbook_export.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/ink_pixels.dart';
import '../../helpers/mock_rpc.dart';
import '../../helpers/stroke_1_3_1.dart' as old;

const _start = Offset(540, 720);
const _pink = Color(0xFFF07C9B);

/// Every direction, flat ones and tiny ones.
final List<Offset> _drags = [
  for (final x in <double>[-300, -7, 0, 7, 300])
    for (final y in <double>[-400, -7, 0, 7, 400])
      if (x != 0 || y != 0) Offset(x, y),
  const Offset(200, 0.4),
  const Offset(-0.4, -200),
  const Offset(4.3, 4.3),
];

List<Offset> _offsets(List<double> flat) => [
  for (var i = 0; i < flat.length; i += 2) Offset(flat[i], flat[i + 1]),
];

Rect _boundsOf(Iterable<Offset> points) => points
    .map((p) => Rect.fromPoints(p, p))
    .reduce((a, b) => a.expandToInclude(b));

List<Offset> _points(
  CanvasShape shape,
  Offset from,
  Offset to, {
  double width = 8,
}) => _offsets(shapePoints(shape, from, to, width: width)!);

const _boxed = [
  CanvasShape.rectangle,
  CanvasShape.rounded,
  CanvasShape.ellipse,
  CanvasShape.hexagon,
  CanvasShape.bubble,
];

/// A controller with [shape] chosen, one logical unit per four pixels.
CanvasController _controller(
  CanvasShape? shape, {
  StrokeTool tool = StrokeTool.pen,
}) => CanvasController()
  ..setViewportSize(const Size(270, 360))
  ..setTool(tool)
  ..setColor(_pink)
  ..setShape(shape);

/// Where [logical] is on the screen of [_controller].
Offset _screen(Offset logical) => logical / 4;

void _drag(CanvasController c, Offset from, Offset to) => c
  ..strokeStart(_screen(from))
  ..strokeUpdate(_screen(Offset.lerp(from, to, 0.4)! + const Offset(30, 9)))
  ..strokeUpdate(_screen(to))
  ..strokeEnd();

/// One of every shape, with the pen and with the marker, over each other, some
/// of them going past the edge.
CanvasController _full() {
  final c = _controller(null);
  _drag(c, const Offset(20, 700), const Offset(1060, 760));
  for (final (i, shape) in CanvasShape.values.indexed) {
    for (final tool in [StrokeTool.pen, StrokeTool.marker]) {
      c
        ..setTool(tool)
        ..setShape(shape)
        ..setWidth(tool == StrokeTool.pen ? 14 : 40);
      final from = Offset(80 + i % 3 * 340, 100 + i ~/ 3 * 420);
      _drag(c, from, from + Offset(tool == StrokeTool.pen ? 260 : 420, 330));
    }
  }
  c.setTool(StrokeTool.eraser);
  _drag(c, const Offset(100, 100), const Offset(1000, 1300));
  return c;
}

Future<InkPixels> _decoded(List<int> png) async {
  final codec = await instantiateImageCodec(Uint8List.fromList(png));
  return InkPixels.ofImage((await codec.getNextFrame()).image);
}

class _Listener implements LocalStrokeListener {
  final events = <String>[];

  @override
  void localStrokeStarted(ActiveStroke stroke) => events.add('start');
  @override
  void localStrokePointsAdded(ActiveStroke stroke) => events.add('points');
  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) =>
      events.add('end ${pieces.length}');
  @override
  void localStrokeCancelled(String id) => events.add('cancel');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the points of', () {
    test('every shape are right for saving, in every direction', () {
      final starts = [
        _start,
        const Offset(2, 3),
        const Offset(1079, 1438),
        const Offset(-39, 1479),
      ];
      final allowed = CanvasSpace.bounds.inflate(CanvasSpace.margin);
      for (final shape in CanvasShape.values) {
        for (final from in starts) {
          for (final drag in [..._drags, const Offset(3000, -2500)]) {
            for (final width in [1.0, 80.0]) {
              final reason = '$shape $from $drag';
              final flat = shapePoints(shape, from, from + drag, width: width)!;
              expect(flat.length, inInclusiveRange(4, 400), reason: reason);
              for (final v in flat) {
                expect((v * 10 - (v * 10).round()).abs(), lessThan(1e-6));
              }
              final points = _offsets(flat);
              for (final (i, p) in points.indexed) {
                expect(
                  p.dx >= allowed.left &&
                      p.dx <= allowed.right &&
                      p.dy >= allowed.top &&
                      p.dy <= allowed.bottom,
                  isTrue,
                  reason: '$reason $p',
                );
                if (i > 0) expect(p, isNot(points[i - 1]), reason: reason);
              }
            }
          }
        }
      }
    });

    test('shapes in a box fill the box, wherever it was dragged to', () {
      for (final shape in _boxed) {
        for (final drag in _drags) {
          final box = Rect.fromPoints(_start, _start + drag);
          final bounds = _boundsOf(_points(shape, _start, _start + drag));
          for (final (a, b) in [
            (bounds.left, box.left),
            (bounds.right, box.right),
            (bounds.top, box.top),
            (bounds.bottom, box.bottom),
          ]) {
            // The curves have 72 sides: a little is missing between two.
            expect((a - b).abs(), lessThan(1), reason: '$shape $drag');
          }
        }
      }
    });

    test('a square and a circle have equal sides, towards the finger', () {
      for (final shape in [CanvasShape.square, CanvasShape.circle]) {
        for (final drag in _drags) {
          final side = math.max(drag.dx.abs(), drag.dy.abs());
          final corner = Offset(
            drag.dx < 0 ? -side : side,
            drag.dy < 0 ? -side : side,
          );
          final box = Rect.fromPoints(_start, _start + corner);
          final bounds = _boundsOf(_points(shape, _start, _start + drag));
          expect((bounds.width - side).abs(), lessThan(1), reason: '$drag');
          expect((bounds.height - side).abs(), lessThan(1), reason: '$drag');
          expect((bounds.center - box.center).distance, lessThan(1));
        }
      }
    });

    test('closed shapes end where they started', () {
      for (final shape in CanvasShape.values.skip(2)) {
        for (final drag in _drags) {
          final points = _points(shape, _start, _start + drag);
          expect(points.first, points.last, reason: '$shape $drag');
        }
      }
    });

    test('a line snaps to 15 degrees when it is within 3', () {
      double angleOf(double degrees, CanvasShape shape) {
        final to = _start + Offset.fromDirection(degrees * math.pi / 180, 400);
        final points = _points(shape, _start, to);
        expect(points.first, _start);
        final line = points[1] - points.first;
        expect(line.distance, closeTo(400, 0.2), reason: 'as long as the drag');
        return line.direction * 180 / math.pi;
      }

      for (final shape in [CanvasShape.line, CanvasShape.arrow]) {
        for (var at = -165; at <= 165; at += 15) {
          for (final off in [-2.9, -1.0, 0.0, 1.0, 2.9]) {
            expect(angleOf(at + off, shape), closeTo(at, 0.05));
          }
          for (final off in [-7.0, -3.1, 3.1, 7.0]) {
            expect(angleOf(at + off, shape), closeTo(at + off, 0.05));
          }
        }
        expect(angleOf(179, shape).abs(), closeTo(180, 0.05));
        expect(angleOf(-178, shape).abs(), closeTo(180, 0.05));
      }
    });

    test('the head of an arrow grows with the line, not past its shaft', () {
      double head(double length, double width) {
        final points = _points(
          CanvasShape.arrow,
          _start,
          _start + Offset(length, 0),
          width: width,
        );
        expect(points, hasLength(5));
        expect(points[1], points[3]);
        final wings = (points[2] - points[1], points[4] - points[1]);
        expect(wings.$1.distance, closeTo(wings.$2.distance, 0.2));
        return wings.$1.distance;
      }

      expect(head(400, 4), closeTo(24, 0.2));
      expect(head(400, 20), closeTo(64, 0.2));
      expect(head(20, 20), closeTo(9, 0.2));
    });

    test('nothing for less than 6 units', () {
      for (final shape in CanvasShape.values) {
        for (final drag in const [
          Offset.zero,
          Offset(5.9, 0),
          Offset(-4.2, 4.2),
        ]) {
          expect(shapePoints(shape, _start, _start + drag, width: 8), isNull);
        }
        expect(
          shapePoints(shape, _start, _start - const Offset(0, 6), width: 8),
          isNotNull,
        );
      }
    });

    test('leaving the canvas does not bend what stays on it', () async {
      Future<InkPixels> paint(List<double> points) => InkPixels.of(
        const Size(540, 720),
        (canvas) => canvas
          ..scale(0.5)
          ..drawPath(shapePath(points), shapePaint(StrokeTool.pen, _pink, 30)),
      );
      const wide = Size(9000, 9000);
      const shift = Offset(4000, 4000);
      var ink = 0.0;
      for (final shape in CanvasShape.values) {
        for (final (from, to) in const [
          (Offset(500, 700), Offset(1700, 2600)),
          (Offset(500, 700), Offset(-900, 200)),
          (Offset(-30, -30), Offset(1115, 1475)),
          (Offset(300, 1300), Offset(700, 1900)),
        ]) {
          final cut = shapePoints(shape, from, to, width: 30)!;
          // The same with room for all of it.
          final whole = shapePoints(
            shape,
            from + shift,
            to + shift,
            width: 30,
            canvas: wide,
          )!;
          final a = await paint(cut);
          final b = await paint([for (final v in whole) v - 4000]);
          // Points are rounded: only the soft rim may differ.
          expect(
            a.shareDifferent(b, by: 60),
            lessThan(0.00002),
            reason: '$shape $from $to',
          );
          ink += b.ink;
        }
      }
      expect(ink, greaterThan(100000));
    });
  });

  group('drawing', () {
    test('shows the shape while the finger moves, and keeps just that', () {
      for (final shape in CanvasShape.values) {
        for (final tool in [StrokeTool.pen, StrokeTool.marker]) {
          final c = _controller(shape, tool: tool)..setWidth(20);
          final listener = c.strokeListener = _Listener();
          c.strokeStart(_screen(_start));
          expect(c.activeStroke, isNull);
          c.strokeUpdate(_screen(_start + const Offset(3, 3)));
          expect(c.activeStroke, isNull, reason: 'too small');
          c.strokeUpdate(_screen(const Offset(200, 300)));
          expect(c.activeStroke!.shape, isTrue);
          c.strokeUpdate(_screen(const Offset(900, 1000)));
          final active = c.activeStroke!;
          expect(
            active.points,
            shapePoints(shape, _start, const Offset(900, 1000), width: 20),
          );
          c.strokeEnd();
          expect(c.activeStroke, isNull);
          final stroke = c.document.unsaved.single;
          expect(stroke.id, active.id);
          expect(stroke.points, active.points);
          expect((stroke.tool, stroke.shape), (tool, true));
          expect((stroke.width, stroke.color), (20, _pink));
          expect(stroke.brush, isNull);
          expect(stroke.paintOrder, 1);
          // Nobody hears of it before it is finished.
          expect(listener.events, ['end 1']);
          c.dispose();
        }
      }
    });

    test('too small a drag leaves nothing, not even to undo', () {
      final c = _controller(CanvasShape.circle);
      final listener = c.strokeListener = _Listener();
      c
        ..strokeStart(_screen(_start))
        ..strokeEnd()
        ..strokeStart(_screen(_start))
        ..strokeUpdate(_screen(const Offset(900, 900)))
        ..strokeUpdate(_screen(_start + const Offset(4, 4)))
        ..strokeEnd();
      expect(c.document.strokes, isEmpty);
      expect(c.document.canUndo, isFalse);
      expect(listener.events, isEmpty);
      c.dispose();
    });

    test('undo takes the whole shape, redo brings it back', () {
      final c = _controller(CanvasShape.bubble);
      _drag(c, _start, const Offset(900, 1100));
      _drag(c, _start, const Offset(200, 300));
      final [first, second] = c.document.strokes;
      c.undo();
      expect(c.document.strokes, [first]);
      c.undo();
      expect(c.document.strokes, isEmpty);
      c
        ..redo()
        ..redo();
      expect(
        [for (final s in c.document.strokes) s.points],
        [first.points, second.points],
      );
      expect(c.document.strokes.every((s) => s.shape), isTrue);
      c.dispose();
    });

    test('the shape stays until lines by hand are picked again', () {
      final c = _controller(null)..setBrush('brush_dip');
      c.setShape(CanvasShape.square);
      expect(c.drawsShapes, isTrue);
      expect(c.brush, 'brush_dip');
      _drag(c, _start, const Offset(900, 1100));
      c.setTool(StrokeTool.marker);
      _drag(c, _start, const Offset(900, 1100));
      // The eraser rubs out by hand.
      c.setTool(StrokeTool.eraser);
      expect(c.shape, CanvasShape.square);
      expect(c.drawsShapes, isFalse);
      _drag(c, _start, const Offset(900, 1100));
      // Another shape brings the marker back.
      c.setShape(CanvasShape.line);
      expect(c.tool, StrokeTool.marker);
      _drag(c, _start, const Offset(900, 1100));
      c
        ..setTool(StrokeTool.pen)
        ..setShape(null);
      _drag(c, _start, const Offset(900, 1100));
      expect(
        [for (final s in c.document.strokes) (s.tool.name, s.shape, s.brush)],
        [
          ('pen', true, null),
          ('marker', true, null),
          ('eraser', false, null),
          ('marker', true, null),
          ('pen', false, 'brush_dip'),
        ],
      );
      c.dispose();
    });

    test('changing the tool or the shape drops what is being dragged', () {
      for (final change in <void Function(CanvasController)>[
        (c) => c.setTool(StrokeTool.eraser),
        (c) => c.setTool(StrokeTool.marker),
        (c) => c.setShape(CanvasShape.line),
        (c) => c.setShape(null),
        (c) => c.setBrush('brush_dip'),
      ]) {
        final c = _controller(CanvasShape.circle)
          ..strokeStart(_screen(_start))
          ..strokeUpdate(_screen(const Offset(900, 900)));
        change(c);
        expect(c.activeStroke, isNull);
        c
          ..strokeUpdate(_screen(const Offset(200, 900)))
          ..strokeEnd();
        expect(c.document.strokes, isEmpty);
        c.dispose();
      }
    });

    test('a second finger drops it and zooms, however late it comes', () {
      for (final shape in [CanvasShape.circle, null]) {
        final c = _controller(shape);
        final fingers = CanvasGestureTracker(c)
          ..pointerDown(1, const Offset(50, 50))
          ..pointerMove(1, const Offset(150, 150))
          ..pointerDown(
            2,
            const Offset(100, 250),
            timestamp: const Duration(milliseconds: 900),
          )
          ..pointerMove(2, const Offset(100, 330));
        if (shape == null) {
          // A line by hand goes on: that was a palm.
          expect(c.activeStroke, isNotNull);
          expect(c.viewport.zoom, 1);
        } else {
          expect(c.activeStroke, isNull);
          expect(c.viewport.zoom, greaterThan(1));
        }
        fingers
          ..pointerUp(2)
          ..pointerUp(1);
        expect(c.document.strokes, hasLength(shape == null ? 1 : 0));
        c.dispose();
      }
    });

    test('zoomed in, corners are where the finger was', () {
      final c = _controller(CanvasShape.rectangle)
        ..transformStart(const Offset(135, 180), 100)
        ..transformUpdate(const Offset(100, 150), 330)
        ..transformEnd();
      const from = Offset(60, 70);
      const to = Offset(200, 300);
      final (a, b) = (c.viewport.toLogical(from), c.viewport.toLogical(to));
      c
        ..strokeStart(from)
        ..strokeUpdate(to)
        ..strokeEnd();
      final points = _offsets(c.document.strokes.single.points);
      expect((points[0] - a).distance, lessThan(0.1));
      expect((points[2] - b).distance, lessThan(0.1));
      c.dispose();
    });
  });

  group('the picture', () {
    test('is of straight lines with the corners in place', () async {
      final c = _controller(CanvasShape.rectangle)..setWidth(40);
      _drag(c, const Offset(200, 200), const Offset(800, 1000));
      final screen = InkScreen(c, size: const Size(540, 720));
      final pixels = (await screen.settle()).$1;
      Color at(double x, double y) {
        final p = c.viewport.toScreen(Offset(x, y));
        final i = (p.dy.floor() * 540 + p.dx.floor()) * 4;
        return Color.fromARGB(
          255,
          pixels.bytes[i],
          pixels.bytes[i + 1],
          pixels.bytes[i + 2],
        );
      }

      for (final (x, y) in const [
        (200.0, 200.0),
        (800.0, 200.0),
        (800.0, 1000.0),
        (200.0, 1000.0),
        (500.0, 186.0),
        (500.0, 214.0),
        (186.0, 600.0),
      ]) {
        expect(at(x, y), _pink, reason: '$x $y');
      }
      for (final (x, y) in const [
        (500.0, 600.0),
        (230.0, 230.0),
        (500.0, 170.0),
      ]) {
        expect(at(x, y), const Color(0xFFFFFFFF), reason: '$x $y');
      }
      screen.dispose();
    });

    test('of a marker is even, also where the shape meets itself', () async {
      final stroke = Stroke(
        id: 's',
        tool: StrokeTool.marker,
        color: _pink,
        width: 60,
        points: shapePoints(
          CanvasShape.arrow,
          const Offset(100, 700),
          const Offset(900, 700),
          width: 60,
        )!,
        shape: true,
      );
      final pixels = await InkPixels.of(
        const Size(540, 720),
        (canvas) => paintStroke(canvas..scale(0.5), stroke),
      );
      final tones = <int>{
        for (var i = 0; i < pixels.bytes.length ~/ 4; i++) pixels.darkness(i),
      };
      final most = tones.reduce(math.max);
      expect(pixels.darkness(350 * 540 + 200), most);
      expect(pixels.darkness(350 * 540 + 440), most);
    });

    test('is the same while it is dragged and after', () async {
      for (final shape in CanvasShape.values) {
        for (final tool in [StrokeTool.pen, StrokeTool.marker]) {
          final c = _controller(shape, tool: tool)..setWidth(26);
          final screen = InkScreen(c);
          c
            ..strokeStart(_screen(const Offset(240, 200)))
            ..strokeUpdate(_screen(const Offset(500, 400)));
          await screen.frame();
          c.strokeUpdate(_screen(const Offset(900, 1100)));
          final during = await screen.frame();
          c.strokeEnd();
          final after = (await screen.settle()).$1;
          expect(during.ink, greaterThan(20));
          expect(during.differenceTo(after), lessThanOrEqualTo(2));
          screen.dispose();
        }
      }
    });

    test('is the same everywhere it can be seen', () async {
      final c = _full();
      final screen = InkScreen(c, size: const Size(540, 720));
      final here = (await screen.settle()).$1;
      final strokes = c.document.strokes;
      expect(strokes.where((s) => s.shape), hasLength(18));

      Future<void> expectSame(List<Stroke> there, String where) async {
        expect(there, strokes, reason: where);
        final document = DrawingDocument();
        for (final stroke in there) {
          document.addRemote(stroke, authorId: 'u-1');
        }
        final other = CanvasController(document: document);
        final otherScreen = InkScreen(other, size: const Size(540, 720));
        final pixels = (await otherScreen.settle()).$1;
        expect(pixels.differenceTo(here), 0, reason: where);
        otherScreen.dispose();
      }

      // On another device, over the live channel.
      final message =
          LiveEnvelope.decode(
                LiveEvent.strokesAdd,
                jsonDecode(
                  jsonEncode(
                    LiveEnvelope('u-1', StrokesAddMessage(strokes)).toPayload(),
                  ),
                ) as Map<String, dynamic>,
              )!.message
              as StrokesAddMessage;
      await expectSame(message.strokes, 'another device');

      // Saved, and read from a board, a round and a post.
      final server = MockRpc()
        ..answer = [
          for (final (i, s) in strokes.indexed)
            {'id': s.id, 'seq': i + 1, 'paint_order': s.paintOrder},
        ];
      await SupabaseStrokesRepository(server.client).saveStrokes('b', strokes);
      final sent = server.calls.last.params['p_strokes'] as List;
      server.answer = [
        for (final (i, s) in sent.indexed)
          {
            ...s as Map<String, dynamic>,
            'shape': s['shape'] ?? false,
            'brush': null,
            'seq': i + 1,
            'drawing_id': null,
            'author_id': 'u-1',
          },
      ];
      List<Stroke> unsaved(Iterable<Stroke> read) => [
        for (final s in read) Stroke.fromJson(s.toJson()),
      ];
      final board = await SupabaseStrokesRepository(server.client)
          .fetchStrokes('b');
      await expectSame(unsaved(board), 'reopened');
      final round = await SupabaseChallengeRepository(server.client)
          .fetchRoundStrokes('r');
      await expectSame(unsaved(round.map((s) => s.stroke)), 'a round');
      final post = await SupabaseCommunityRepository(server.client)
          .postStrokes('p');
      await expectSame(unsaved(post), 'a post');

      // In a thumbnail and an export.
      final direct = await InkPixels.of(const Size(540, 720), (canvas) {
        canvas
          ..scale(0.5)
          ..saveLayer(CanvasSpace.bounds, Paint());
        for (final stroke in strokes) {
          paintStroke(canvas, stroke);
        }
        canvas.restore();
      });
      for (final png in [
        await renderThumbnail(post),
        await renderScrapbookPng(
          strokes: board,
          items: const [],
          loadImage: (_, _) async => null,
          scale: 0.5,
        ),
      ]) {
        expect(
          (await _decoded(png)).differenceTo(direct),
          lessThanOrEqualTo(3),
        );
      }
      screen.dispose();
    });
  });

  group('the key', () {
    Stroke stroke({bool shape = true, StrokeTool tool = StrokeTool.pen}) =>
        Stroke(
          id: '11111111-1111-4111-8111-111111111111',
          tool: tool,
          color: _pink,
          width: 12,
          points: const [100, 100, 300, 100, 300, 300],
          brush: 'brush_dip',
          shape: shape,
        );

    test('is only there for shapes, which have no brush', () {
      expect(stroke().toJson()['shape'], isTrue);
      expect(stroke().toJson().containsKey('brush'), isFalse);
      expect(stroke(shape: false).toJson().containsKey('shape'), isFalse);
      final eraser = stroke(tool: StrokeTool.eraser);
      expect(eraser.shape, isFalse);
      expect(eraser.toJson().containsKey('shape'), isFalse);
      expect(Stroke.fromJson(stroke().toJson()), stroke());
      expect(stroke(), isNot(stroke(shape: false)));
      expect(stroke().withSeq(3).withPaintOrder(4).shape, isTrue);
    });

    test('with nonsense in it does not lose a live stroke', () {
      for (final shape in [null, 1, 'true', <int>[]]) {
        final read = decodeLiveStroke({...stroke().toJson(), 'shape': shape});
        expect(read!.shape, isFalse);
      }
      expect(decodeLiveStroke(stroke().toJson()), stroke());
    });

    test('1.3.1 reads a shape as a pen line through the same points', () async {
      final json =
          jsonDecode(jsonEncode(stroke().toJson())) as Map<String, dynamic>;
      final read = old.Stroke.fromJson(json);
      expect(read.points, stroke().points);
      final there = await InkPixels.of(
        const Size(270, 360),
        (canvas) => canvas
          ..scale(0.5)
          ..drawPath(
            strokeOutlinePath(read.points, read.width),
            strokePaint(StrokeTool.pen, read.color),
          ),
      );
      final here = await InkPixels.of(
        const Size(270, 360),
        (canvas) => paintStroke(canvas..scale(0.5), stroke()),
      );
      expect(there.ink, greaterThan(here.ink * 0.6));
    });

    test(
      'drafts keep it, and those from before are read as they were',
      () async {
        final folder = await Directory.systemTemp.createTemp('doodle_shapes');
        addTearDown(() => folder.delete(recursive: true));
        final store = FileDraftStore(directory: () async => folder);
        final before = {...stroke(shape: false).toJson()};
        await store.save('a', [stroke(), stroke(shape: false)]);
        expect(await store.load('a'), [stroke(), stroke(shape: false)]);

        // A file as an app without shapes wrote it.
        final file = folder
            .listSync(recursive: true)
            .whereType<File>()
            .singleWhere((f) => f.readAsStringSync().contains('points'));
        final text = file.readAsStringSync().replaceAll(',"shape":true', '');
        expect(text, isNot(contains('shape')));
        file.writeAsStringSync(text);
        final read = await FileDraftStore(directory: () async => folder)
            .load('a');
        expect(read.map((s) => s.shape), [false, false]);
        expect(read.last.toJson(), before);
      },
    );
  });
}
