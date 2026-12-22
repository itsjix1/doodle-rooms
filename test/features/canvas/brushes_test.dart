import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/presentation/canvas_tools.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/rendering/brush_geometry.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_geometry.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/live/domain/live_stroke_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/stroke_1_3_1.dart' as old;

const _id = '11111111-1111-4111-8111-111111111111';
const _points = [100.0, 100.0, 220.0, 140.5, 300.0, 100.0, 420.0, 260.0];

Stroke _stroke({
  String? brush = 'brush_dashes',
  StrokeTool tool = StrokeTool.pen,
  List<double> points = _points,
}) => Stroke(
  id: _id,
  tool: tool,
  color: const ui.Color(0xFFF07C9B),
  width: 12,
  points: points,
  brush: brush,
);

Map<String, dynamic> _wire(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

/// The pixels of [path] on a small sheet.
Future<List<int>> _pixels(ui.Path path, ui.Paint paint) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..scale(0.5)
    ..drawPath(path, paint);
  final image = await recorder.endRecording().toImage(260, 180);
  final data = await image.toByteData();
  return data!.buffer.asUint8List();
}

void main() {
  group('a stroke with a brush', () {
    test('stays a pen stroke with one more key', () {
      final json = _wire(_stroke().toJson());
      expect(json['tool'], 'pen');
      expect(json['brush'], 'brush_dashes');
      expect(Stroke.fromJson(json), _stroke());
      expect(_stroke(), isNot(_stroke(brush: null)));
      expect(_stroke().withSeq(4).brush, 'brush_dashes');
    });

    test('a plain one is sent as before', () {
      expect(_stroke(brush: null).toJson().containsKey('brush'), isFalse);
      expect(
        _wire(_stroke(brush: null).toJson()).keys,
        old.Stroke.fromJson(_wire(_stroke(brush: null).toJson())).toJson().keys,
      );
    });

    test('other tools have none', () {
      expect(_stroke(tool: StrokeTool.marker).brush, isNull);
      expect(_stroke(tool: StrokeTool.eraser).brush, isNull);
    });

    test('a brush of a newer version is kept, and drawn as a pen', () {
      final stroke = Stroke.fromJson(
        _wire(_stroke(brush: 'brush_of_tomorrow').toJson()),
      );
      expect(stroke.brush, 'brush_of_tomorrow');
      expect(
        strokePath(stroke).getBounds(),
        strokePath(_stroke(brush: null)).getBounds(),
      );
      expect(
        Stroke.fromJson({..._stroke().toJson(), 'brush': 7}).brush,
        isNull,
      );
    });
  });

  group('version 1.3.1', () {
    test('reads it as a normal pen stroke', () {
      for (final brush in StrokeBrush.values) {
        final json = _wire({..._stroke(brush: brush.id).toJson(), 'seq': 7});
        final read = old.Stroke.fromJson(json);
        expect(read.tool, old.StrokeTool.pen);
        expect(
          [read.id, read.color, read.width, read.points, read.seq],
          [_id, _stroke().color, 12, _points, 7],
        );
      }
    });

    testWidgets('and draws the line a pen draws', (tester) async {
      final read = old.Stroke.fromJson(_wire(_stroke().toJson()));
      final paint = strokePaint(StrokeTool.pen, read.color);
      await tester.runAsync(() async {
        final onOldPhone = await _pixels(
          strokeOutlinePath(read.points, read.width),
          paint,
        );
        final pen = await _pixels(strokePath(_stroke(brush: null)), paint);
        final brush = await _pixels(strokePath(_stroke()), paint);
        expect(onOldPhone, pen);
        expect(brush, isNot(pen));
      });
    });

    test('a new tool would have kept it from opening the board', () {
      expect(
        () => old.Stroke.fromJson({..._stroke().toJson(), 'tool': 'dashes'}),
        throwsArgumentError,
      );
    });
  });

  group('the shape of a brush', () {
    test('stays around the line, also for a dot', () {
      for (final brush in StrokeBrush.values) {
        for (final (points, line) in [
          (_points, const Rect.fromLTRB(100, 100, 420, 260)),
          (const [50.0, 60.0], const Rect.fromLTRB(50, 60, 50, 60)),
          (const [50.0, 60.0, 50.0, 60.0], const Rect.fromLTRB(50, 60, 50, 60)),
        ]) {
          final bounds = brushPath(brush, points, 12).getBounds();
          expect(bounds.isEmpty, isFalse, reason: '${brush.name} $points');
          expect(bounds.isFinite, isTrue);
          final around = line.inflate(12);
          expect(around.expandToInclude(bounds), around, reason: brush.name);
        }
      }
    });

    test('an endless line has a limited number of marks', () {
      final zigzag = [
        for (var i = 0; i < 2000; i++) ...[i.isEven ? 0.0 : 1080.0, i * 0.7],
      ];
      final time = Stopwatch()..start();
      for (final brush in StrokeBrush.values) {
        brushPath(brush, zigzag, 1);
      }
      expect(time.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });

  group('live', () {
    test('the brush is sent, and makes the strokes its author saves', () {
      const begin = StrokeBeginMessage(
        id: _id,
        tool: StrokeTool.pen,
        color: ui.Color(0xFFF07C9B),
        width: 12,
        brush: 'brush_dashes',
      );
      LiveMessage receive(LiveMessage message) => LiveEnvelope.decode(
        message.event,
        _wire(LiveEnvelope('u-1', message).toPayload()),
      )!.message;

      final book = LiveStrokeBook()
        ..begin('u-1', receive(begin) as StrokeBeginMessage)
        ..addPoints(
          'u-1',
          const StrokePointsMessage(id: _id, index: 0, points: _points),
        );
      expect(book[_id]!.brush, 'brush_dashes');
      final pieces = book.end('u-1', StrokeEndMessage(id: _id, count: 4))!;
      expect(pieces.single.brush, 'brush_dashes');

      final whole =
          receive(StrokesAddMessage([_stroke()])) as StrokesAddMessage;
      expect(whole.strokes.single, _stroke());
    });

    test('a brush that makes no sense does not lose the stroke', () {
      for (final brush in [7, 'nonsense', 'brush_${'x' * 40}', <int>[]]) {
        final stroke = decodeLiveStroke({
          ..._stroke().toJson(),
          'brush': brush,
        });
        expect(stroke, _stroke(brush: null));
      }
    });
  });

  group('the toolbar', () {
    late FakeProgressRepository progress;
    late FakeStrokesRepository strokes;
    late String boardId;

    setUp(() {
      progress = FakeProgressRepository();
      strokes = FakeStrokesRepository();
    });

    Future<CanvasController> openRoom(WidgetTester tester) async {
      final boards = FakeBoardsRepository();
      boardId = boards.addBoard().id;
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        strokes: strokes,
        progress: progress,
        locale: const Locale('en'),
      );
      unawaited(
        container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
      );
      await tester.pumpAndSettle();
      return tester.widget<CanvasTools>(find.byType(CanvasTools)).controller;
    }

    Future<void> tapPen(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.edit_rounded));
      await tester.pumpAndSettle();
    }

    testWidgets('locked brushes are greyed out and say how to unlock them', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final canvas = await openRoom(tester);
      expect(find.byType(BrushPanel), findsNothing);
      await tapPen(tester);
      expect(find.byType(BrushPanel), findsOneWidget);
      expect(find.text('Plain line'), findsOneWidget);
      expect(find.text('Reach level 5'), findsOneWidget);
      expect(find.text('Achievement: Ten rounds'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Beads, locked. Reach level 5'),
        ),
        matchesSemantics(
          label: 'Beads, locked. Reach level 5',
          isButton: true,
          hasEnabledState: true,
          hasSelectedState: true,
        ),
      );
      await tester.tap(find.text('Beads'));
      await tester.pumpAndSettle();
      expect(canvas.brush, isNull);
      semantics.dispose();
    });

    testWidgets('an unlocked brush draws and is saved', (tester) async {
      final semantics = tester.ensureSemantics();
      final canvas = await openRoom(tester);
      await tapPen(tester);
      await tester.tap(find.text('Dashes'));
      await tester.pumpAndSettle();
      expect(find.byType(BrushPanel), findsNothing);
      expect(canvas.brush, 'brush_dashes');
      expect(find.bySemanticsLabel('Pen, Dashes'), findsOneWidget);
      semantics.dispose();

      Future<void> draw(double dy) async {
        await tester.dragFrom(
          tester.getCenter(find.byType(DrawingCanvas)) + Offset(0, dy),
          const Offset(80, 40),
        );
        await tester.pump();
      }

      await draw(0);
      canvas.setTool(StrokeTool.marker);
      await draw(40);
      canvas.setBrush(null);
      await draw(80);
      expect(
        [for (final s in canvas.document.unsaved) s.brush],
        ['brush_dashes', null, null],
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(strokes.saved(boardId).first.brush, 'brush_dashes');
    });

    testWidgets('undo and redo keep the brush', (tester) async {
      final canvas = await openRoom(tester);
      canvas.setBrush('brush_dashes');
      await tester.dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)),
        const Offset(80, 40),
      );
      canvas
        ..undo()
        ..redo();
      await tester.pumpAndSettle();
      expect(canvas.document.unsaved.single.brush, 'brush_dashes');
    });

    testWidgets('guests have the plain pen only', (tester) async {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository(),
        progress: progress,
        locale: const Locale('en'),
      );
      await goTo(tester, container, AppRoutes.practice);
      await tapPen(tester);
      expect(find.byType(BrushPanel), findsNothing);
      expect(progress.calls, isEmpty);
    });

    testWidgets('a drawn avatar has no brushes', (tester) async {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        progress: progress,
        locale: const Locale('en'),
      );
      await goTo(tester, container, AppRoutes.avatarDrawing);
      await tapPen(tester);
      expect(find.byType(BrushPanel), findsNothing);
    });
  });
}
