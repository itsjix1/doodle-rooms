import 'dart:async';
import 'dart:math' as math;

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/presentation/canvas_tools.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/magnifier.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:doodle_rooms/features/scrapbook/rendering/item_painting.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_font.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

const _pink = Color(0xFFF07C9B);
const _teal = Color(0xFF2F7A69);

Stroke _line(String id, Color color, double y) => Stroke(
  id: '00000000-0000-4000-8000-0000000000$id',
  tool: StrokeTool.pen,
  color: color,
  width: 60,
  points: [100, y, 980, y],
);

/// The eyedropper on the screens it is on.
void main() {
  setUpAll(loadAppFont);

  late FakeBoardsRepository boards;
  late FakeStrokesRepository strokes;
  late FakeRealtimeHub hub;
  late FakeScrapbook scrapbook;
  late FakeChallengeServer challenge;
  late MemoryDraftStore drafts;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);

  setUp(() {
    boards = FakeBoardsRepository();
    strokes = FakeStrokesRepository();
    hub = FakeRealtimeHub();
    scrapbook = FakeScrapbook();
    challenge = FakeChallengeServer();
    drafts = MemoryDraftStore();
  });

  Future<void> open(
    WidgetTester tester,
    String boardId,
    String language,
  ) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      strokes: strokes,
      realtime: hub,
      scrapbook: scrapbook,
      challenge: challenge,
      drafts: drafts,
      locale: Locale(language),
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
  }

  CanvasController canvasOf(WidgetTester tester) =>
      tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).controller;

  final button = find.byIcon(Icons.colorize_rounded);

  /// Until there is a picture of what is on the canvas now.
  Future<void> look(WidgetTester tester) async {
    final canvas = canvasOf(tester);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      if (i > 25 && canvas.eyedropper.pixels != null) return;
    }
    fail('No picture');
  }

  Offset onScreen(WidgetTester tester, Offset spot) =>
      tester.getTopLeft(find.byType(DrawingCanvas)) +
      canvasOf(tester).viewport.toScreen(spot);

  Future<Color> pick(WidgetTester tester, Offset spot) async {
    await tester.tap(button);
    await tester.pump();
    await look(tester);
    await tester.tapAt(onScreen(tester, spot));
    await tester.pumpAndSettle();
    expect(canvasOf(tester).eyedropper.isActive, isFalse);
    return canvasOf(tester).color;
  }

  for (final language in ['en', 'ar']) {
    testWidgets('picks from a room without a trace, $language', (tester) async {
      final semantics = tester.ensureSemantics();
      final boardId = boards
          .addBoard(boardMembers: [FakeBoardsRepository.me, laila])
          .id;
      await strokes.saveStrokes(boardId, [_line('01', _teal, 300)]);
      await open(tester, boardId, language);
      hub.receiveMessage(
        boardId,
        'u2',
        StrokesAddMessage([_line('02', _pink, 900)]),
      );
      await tester.pumpAndSettle();
      final canvas = canvasOf(tester);
      final label = language == 'en'
          ? 'Pick a color from the drawing'
          : 'التقاط لون من الرسمة';
      bool isOn() => tester
          .getSemantics(find.bySemanticsLabel(label))
          .flagsCollection
          .isSelected
          .toBoolOrNull()!;
      expect(isOn(), isFalse);

      hub.sent.clear();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(isOn(), isTrue);
      await look(tester);

      // Dragged from one line to the other, with the magnifier in view.
      final finger = await tester.startGesture(
        onScreen(tester, const Offset(500, 300)),
      );
      await tester.pump();
      expect(canvas.eyedropper.color, _teal);
      final magnifier = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is MagnifierPainter,
      );
      expect(
        tester.getRect(magnifier),
        tester.getRect(find.byType(DrawingCanvas)),
      );
      await finger.moveTo(onScreen(tester, const Offset(500, 900)));
      await tester.pump();
      expect(canvas.eyedropper.color, _pink);
      await finger.up();
      await tester.pumpAndSettle();
      expect(magnifier, findsNothing);
      expect(isOn(), isFalse);
      expect((canvas.color, canvas.tool), (_pink, StrokeTool.pen));

      expect(await pick(tester, const Offset(500, 300)), _teal);
      expect(
        await pick(tester, const Offset(500, 1300)),
        const Color(0xFFFFFFFF),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(canvas.document.unsaved, isEmpty);
      expect(strokes.saved(boardId), hasLength(1));
      expect(drafts.drafts, isEmpty);
      for (final message in hub.sent) {
        expect(message.event, isNot(startsWith('stroke_')));
        expect(message.event, isNot(contains('cursor')));
      }
      semantics.dispose();
    });
  }

  testWidgets('pressed again, or with a second finger, it ends', (
    tester,
  ) async {
    await open(tester, boards.addBoard().id, 'en');
    final canvas = canvasOf(tester);
    final color = canvas.color;
    await tester.tap(button);
    await look(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(canvas.eyedropper.isActive, isFalse);

    await tester.tap(button);
    await look(tester);
    final center = tester.getCenter(find.byType(DrawingCanvas));
    final first = await tester.startGesture(center);
    await tester.pump(const Duration(seconds: 1));
    final second = await tester.startGesture(center + const Offset(40, 60));
    expect(canvas.eyedropper.isActive, isFalse);
    await second.up();
    await first.up();
    await tester.pumpAndSettle();
    expect(canvas.color, color);
    expect(canvas.document.strokes, isEmpty);
  });

  testWidgets('the photo of a scrapbook, not what is drawn around it', (
    tester,
  ) async {
    const green = Color(0xFF209050);
    final boardId = boards
        .addBoard(
          type: BoardType.scrapbook,
          boardMembers: [FakeBoardsRepository.me, laila],
        )
        .id;
    const photo = '00000000-0000-4000-8000-000000000001';
    final path = '$boardId/$photo.jpg';
    scrapbook.media.files[path] = solidJpeg(400, 300, green);
    scrapbook.server.seed(
      boardId,
      BoardItem(
        id: photo,
        authorId: 'u2',
        content: ImageContent(path: path, width: 400, height: 300),
        transform: ItemTransform(center: Offset(540, 720)),
        z: 1,
        version: 1,
      ),
    );
    await strokes.saveStrokes(boardId, [_line('01', _teal, 720)]);
    await open(tester, boardId, 'en');
    // The photo is decoded by the engine.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    // Someone else holds it: there is a frame and a name on the screen.
    hub.receiveMessage(boardId, 'u2', const ItemLockMessage(photo));
    await tester.pump();

    final picked = await pick(tester, const Offset(540, 720));
    for (final (a, b) in [
      (picked.r, green.r),
      (picked.g, green.g),
      (picked.b, green.b),
    ]) {
      // JPEG.
      expect((a - b).abs() * 255, lessThan(4), reason: '$picked');
    }
    expect(await pick(tester, const Offset(130, 720)), _teal);
    // Right where the frame of the one who holds it is, on the line.
    final canvas = canvasOf(tester);
    final item = scrapbook.server.of(boardId).values.single;
    final corners = ItemPainting().cornersOf(
      item.content,
      item.transform,
      outset: 4 / canvas.viewport.scale,
    );
    final left = corners.map((c) => c.dx).reduce(math.min);
    final frame = onScreen(tester, Offset(left, 720));
    final shown = await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final data = await image.toByteData();
      final p = frame * tester.view.devicePixelRatio;
      final i = (p.dy.floor() * image.width + p.dx.floor()) * 4;
      return Color.fromARGB(
        255,
        data!.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
    });
    int apart(Color a, Color b) =>
        ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) * 255 ~/ 1;
    expect(apart(shown!, _teal), greaterThan(60), reason: 'there is a frame');
    // The shadow of the photo belongs to the picture.
    final beside = await pick(tester, Offset(left, 720));
    expect(apart(beside, _teal), lessThan(12));

    // It does not outlive drawing.
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pumpAndSettle();
    expect(canvasOf(tester).eyedropper.isActive, isFalse);
  });

  testWidgets('in a versus round there is only the own drawing', (
    tester,
  ) async {
    final boardId = boards
        .addBoard(
          type: BoardType.challenge,
          boardMembers: [FakeBoardsRepository.me, laila],
        )
        .id;
    challenge.addBoard(
      boardId,
      members: () => {'user-1', 'u2'},
      admins: () => {'user-1'},
      options: const ChallengeOptions(mode: ChallengeMode.versus, minutes: 5),
      isPrivate: true,
    );
    await open(tester, boardId, 'ar');
    await tester.ensureVisible(find.text('ابدأ الآن'));
    await tester.pump();
    await tester.tap(find.text('ابدأ الآن'));
    await tester.pumpAndSettle();
    // Someone who sends what nobody may see yet.
    hub.receiveMessage(
      boardId,
      'u2',
      StrokesAddMessage([_line('02', _pink, 900)]),
    );
    final canvas = canvasOf(tester)
      ..setColor(_teal)
      ..setWidth(30);
    await tester.dragFrom(
      onScreen(tester, const Offset(200, 400)),
      const Offset(120, 0),
    );
    await tester.pump();
    canvas.setColor(const Color(0xFF000000));

    hub.sent.clear();
    expect(await pick(tester, const Offset(500, 900)), const Color(0xFFFFFFFF));
    expect(await pick(tester, const Offset(300, 400)), _teal);
    expect(canvas.document.unsaved, hasLength(lessThanOrEqualTo(1)));
    for (final message in hub.sent) {
      expect(message.event, isNot(startsWith('stroke')));
    }

    // When the time is up it is over, and nothing is picked.
    await tester.tap(button);
    await look(tester);
    final finger = await tester.startGesture(
      onScreen(tester, const Offset(500, 900)),
    );
    canvas.drawingEnabled = false;
    expect(canvas.eyedropper.isActive, isFalse);
    await finger.up();
    expect(canvas.color, _teal);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished board has none', (tester) async {
    final boardId = boards.addBoard(status: BoardStatus.finished).id;
    await open(tester, boardId, 'en');
    expect(find.byType(CanvasTools), findsNothing);
    expect(button, findsNothing);
  });

  testWidgets('practice and the drawn avatar have it too', (tester) async {
    for (final route in [AppRoutes.practice, AppRoutes.avatarDrawing]) {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        locale: const Locale('en'),
      );
      await goTo(tester, container, route);
      expect(button, findsOneWidget);
      final color = await pick(
        tester,
        canvasOf(tester).viewport.canvasSize.center(Offset.zero),
      );
      expect(color.a, 1);
    }
  });

  testWidgets('the colour row fits 360 in one line', (tester) async {
    for (final language in ['en', 'ar']) {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await open(tester, boards.addBoard().id, language);
      expect(tester.takeException(), isNull);
      final cells = find.descendant(
        of: find.byType(ColorRow),
        matching: find.byType(InkResponse),
      );
      expect(cells, findsNWidgets(10));
      final rects = [
        for (final e in cells.evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ]..sort((a, b) => a.left.compareTo(b.left));
      for (final (i, rect) in rects.indexed) {
        expect(rect.width, greaterThan(33));
        expect(rect.height, 48);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        if (i > 0) expect(rect.left, closeTo(rects[i - 1].right, 0.01));
      }
      // The last one, next to the one for any colour.
      final x = tester.getCenter(button).dx;
      expect(x, language == 'en' ? greaterThan(300) : lessThan(60));
    }
  });
}
