import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/presentation/canvas_tools.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/room_canvas_widgets.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/app_font.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeBoardsRepository boards;
  late FakeStrokesRepository strokes;
  late FakeRealtimeHub hub;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);
  final omar = FakeBoardsRepository.member('u3', 'عمر', minutesAgo: 3);

  // The votes are shortened when their text has no room.
  setUpAll(loadAppFont);

  setUp(() {
    boards = FakeBoardsRepository();
    strokes = FakeStrokesRepository();
    hub = FakeRealtimeHub();
    boardId = boards
        .addBoard(boardMembers: [FakeBoardsRepository.me, laila, omar])
        .id;
  });

  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    String? id,
    Locale? locale,
  }) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      strokes: strokes,
      realtime: hub,
      locale: locale,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(id ?? boardId)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('خيارات اللوحة'));
    await tester.pumpAndSettle();
  }

  /// A finished board has nothing in its menu but its deletion.
  Future<void> expectOnlyDeletion(WidgetTester tester) async {
    await openMenu(tester);
    expect(find.text('حذف للجميع'), findsOneWidget);
    expect(find.text('مغادرة اللوحة'), findsNothing);
    expect(find.text('التصويت لإنهاء اللوحة'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  }

  Future<void> drawLine(WidgetTester tester) => tester
      .dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)),
        const Offset(80, 40),
      )
      .then((_) => tester.pump());

  group('live room', () {
    testWidgets('shows who is in the room', (tester) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      expect(hub.channelOf('user-1').joined, isTrue);
      expect(find.bySemanticsLabel('سارة، مشرف، في الغرفة'), findsOneWidget);
      expect(find.bySemanticsLabel('ليلى، ليس في الغرفة'), findsOneWidget);

      hub.setRemotePresence(boardId, [
        {'user_id': 'u2', 'display_name': 'ليلى', 'avatar_color': '#F07C9B'},
      ]);
      await tester.pump();
      expect(find.bySemanticsLabel('ليلى، في الغرفة'), findsOneWidget);
      expect(find.bySemanticsLabel('عمر، ليس في الغرفة'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets("shows another member's stroke and pen while they draw", (
      tester,
    ) async {
      await openRoom(tester);
      final id = const Uuid().v4();
      hub
        ..receiveMessage(
          boardId,
          'u2',
          StrokeBeginMessage(
            id: id,
            tool: StrokeTool.pen,
            color: const Color(0xFF2F7A68),
            width: 12,
          ),
        )
        ..receiveMessage(
          boardId,
          'u2',
          StrokePointsMessage(id: id, index: 0, points: [100, 100, 400, 300]),
        );
      await tester.pump();
      await tester.pump();

      // Her name follows her pen.
      expect(find.text('ليلى'), findsOneWidget);

      hub.receiveMessage(boardId, 'u2', StrokeEndMessage(id: id, count: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('ليلى'), findsNothing, reason: 'the pen faded away');
      // Other members' strokes are not this user's to save.
      expect(
        tester
            .widget<SaveDrawingButton>(find.byType(SaveDrawingButton))
            .unsavedCount,
        0,
      );
    });

    testWidgets('a quiet indicator while reconnecting; drawing goes on', (
      tester,
    ) async {
      await openRoom(tester);
      final channel = hub.channelOf('user-1')..disconnect();
      await tester.pump();
      expect(find.text('جارٍ إعادة الاتصال…'), findsOneWidget);

      await drawLine(tester);
      expect(
        tester
            .widget<SaveDrawingButton>(find.byType(SaveDrawingButton))
            .unsavedCount,
        1,
      );
      expect(hub.sentPayloads(LiveEvent.strokeBegin), isEmpty);

      channel.connect();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('جارٍ إعادة الاتصال…'), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      // What was drawn offline went out after reconnecting.
      expect(hub.sentPayloads(LiveEvent.strokesAdd), hasLength(1));
    });
  });

  group('finish vote', () {
    Finder chip(String text) => find.text(text);

    testWidgets('voting asks first, then shows the progress', (tester) async {
      await openRoom(tester);
      expect(chip('1/3 للإنهاء'), findsNothing);

      await openMenu(tester);
      await tester.tap(find.text('التصويت لإنهاء اللوحة'));
      await tester.pumpAndSettle();
      expect(find.text('إنهاء هذه اللوحة؟'), findsOneWidget);
      await tester.tap(find.text('صوّت'));
      await tester.pumpAndSettle();

      expect(boards.voteCalls, [boardId]);
      expect(chip('1/3 للإنهاء'), findsOneWidget);
      expect(find.text('تم تسجيل تصويتك.'), findsOneWidget);
      expect(hub.sentPayloads(LiveEvent.voteChanged), hasLength(1));

      // And it can be taken back.
      await openMenu(tester);
      await tester.tap(find.text('سحب تصويتي'));
      await tester.pumpAndSettle();
      expect(boards.cancelVoteCalls, [boardId]);
      expect(chip('1/3 للإنهاء'), findsNothing);
      // A private room: voice has the rest of the row, no seats.
      expect(find.text('3 من 4'), findsNothing);
    });

    testWidgets('cancelling the dialog does not vote', (tester) async {
      await openRoom(tester);
      await openMenu(tester);
      await tester.tap(find.text('التصويت لإنهاء اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(boards.voteCalls, isEmpty);
    });

    testWidgets('unsaved strokes are saved before voting', (tester) async {
      await openRoom(tester);
      await drawLine(tester);

      await openMenu(tester);
      await tester.tap(find.text('التصويت لإنهاء اللوحة'));
      await tester.pumpAndSettle();
      expect(find.text('احفظ رسمك أولًا'), findsOneWidget);
      await tester.tap(find.text('حفظ ومتابعة'));
      await tester.pumpAndSettle();

      expect(strokes.saved(boardId), hasLength(1));
      expect(find.text('إنهاء هذه اللوحة؟'), findsOneWidget);
      await tester.tap(find.text('صوّت'));
      await tester.pumpAndSettle();
      expect(boards.voteCalls, [boardId]);
    });

    testWidgets("another member's vote shows up right away", (tester) async {
      await openRoom(tester);
      boards.votes[boardId] = {'u2'};
      hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
      await tester.pumpAndSettle();
      expect(chip('1/3 للإنهاء'), findsOneWidget);

      await openMenu(tester);
      expect(find.text('التصويت لإنهاء اللوحة'), findsOneWidget);
    });

    testWidgets('the deciding vote finishes the board with a celebration', (
      tester,
    ) async {
      boards.votes[boardId] = {'u2'};
      await openRoom(tester);
      expect(chip('1/3 للإنهاء'), findsOneWidget);

      await openMenu(tester);
      await tester.tap(find.text('التصويت لإنهاء اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('صوّت'));
      await tester.pumpAndSettle();

      expect(boards.boards[boardId]!.status, BoardStatus.finished);
      expect(find.text('اكتملت اللوحة!'), findsOneWidget);
      await tester.tap(find.text('عرض الرسم'));
      await tester.pumpAndSettle();

      // Read-only now.
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      expect(find.byType(CanvasTools), findsNothing);
      expect(find.byType(SaveDrawingButton), findsNothing);
      await expectOnlyDeletion(tester);
      // The members are still in the room together.
      expect(hub.channelOf('user-1').closed, isFalse);
    });

    testWidgets('a board finished by the others turns read-only here', (
      tester,
    ) async {
      await openRoom(tester);
      await drawLine(tester);
      boards.finishBoard(boardId);
      hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
      await tester.pumpAndSettle();

      expect(find.text('اكتملت اللوحة!'), findsOneWidget);
      await tester.tap(find.text('عرض الرسم'));
      await tester.pumpAndSettle();
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      expect(find.byType(CanvasTools), findsNothing);
      // Drawing does nothing.
      await drawLine(tester);
      expect(strokes.saveCalls, isEmpty);
    });

    testWidgets('a vote on a board that just closed says so', (tester) async {
      await openRoom(tester);
      await openMenu(tester);
      await tester.tap(find.text('التصويت لإنهاء اللوحة'));
      await tester.pumpAndSettle();
      boards.finishBoard(boardId);
      await tester.tap(find.text('صوّت'));
      await tester.pumpAndSettle();
      expect(
        find.text('انتهت هذه اللوحة ولم يعد ممكنًا الانضمام إليها.'),
        findsOneWidget,
      );
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
    });
  });

  group('finished boards', () {
    testWidgets('open read-only, with a banner and no live channel', (
      tester,
    ) async {
      strokes.seed(boardId, [
        Stroke(
          id: const Uuid().v4(),
          tool: StrokeTool.pen,
          color: const Color(0xFF1E1E24),
          width: 8,
          points: const [100, 100, 600, 600],
        ),
      ]);
      boards.finishBoard(boardId);
      await openRoom(tester);

      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsOneWidget);
      expect(find.byType(CanvasTools), findsNothing);
      expect(find.byType(SaveDrawingButton), findsNothing);
      await expectOnlyDeletion(tester);
      expect(find.text('اكتملت اللوحة!'), findsNothing, reason: 'no party');
      expect(hub.channels, isEmpty);

      await drawLine(tester);
      expect(strokes.saveCalls, isEmpty);
    });

    testWidgets('are listed in the profile, newest first, page by page', (
      tester,
    ) async {
      final now = DateTime.now();
      for (var i = 0; i < 23; i++) {
        final board = boards.addBoard(
          id: 'done-${i.toString().padLeft(2, '0')}',
          title: 'لوحة $i',
          code: 'DNE${i.toString().padLeft(3, '2')}'.substring(0, 6),
        );
        boards.finishBoard(board.id, at: now.subtract(Duration(hours: i)));
      }
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        strokes: strokes,
        realtime: hub,
      );
      await goTo(tester, container, AppRoutes.profile);

      expect(find.text('لوحاتي المكتملة'), findsOneWidget);
      expect(find.text('لوحة 0'), findsOneWidget);
      expect(find.text('لوحة 22'), findsNothing);
      expect(boards.finishedCalls.single.afterId, isNull);

      await tester.scrollUntilVisible(
        find.text('عرض المزيد'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('عرض المزيد'));
      await tester.pumpAndSettle();
      expect(boards.finishedCalls.last.afterId, 'done-19');
      await tester.scrollUntilVisible(
        find.text('لوحة 22'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('عرض المزيد'), findsNothing);

      await tester.tap(find.text('لوحة 22'));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.boardPath('done-22'));
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
    });

    testWidgets('the profile says when there are none yet', (tester) async {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        realtime: hub,
      );
      await goTo(tester, container, AppRoutes.profile);
      expect(
        find.text('ستظهر هنا اللوحات التي تُكملها مع أصدقائك.'),
        findsOneWidget,
      );
    });
  });
}
