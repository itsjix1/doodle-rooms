import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';

import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/voice/data/voice_room.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// Removing members from an open room: what the removed user, the admin and
/// the others see.
void main() {
  const title = 'قطط في الفضاء';
  const goneMessage = 'لم تعد عضوًا في لوحة «$title».';

  late FakeBoardsRepository boards;
  late FakeRealtimeHub hub;
  late FakeVoice voice;
  late MemoryDraftStore drafts;
  late String boardId;

  final laila = FakeBoardsRepository.member(
    'u2',
    'ليلى',
    role: BoardRole.admin,
    minutesAgo: 90,
  );
  final omar = FakeBoardsRepository.member('u3', 'عمر', minutesAgo: 3);

  setUp(() {
    boards = FakeBoardsRepository();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
    drafts = MemoryDraftStore();
  });

  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    BoardVisibility visibility = BoardVisibility.private,
    Locale? locale,
  }) async {
    boardId = boards
        .addBoard(
          title: title,
          visibility: visibility,
          boardMembers: [FakeBoardsRepository.me, laila, omar],
        )
        .id;
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      realtime: hub,
      voice: voice,
      drafts: drafts,
      locale: locale,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DrawingCanvas), findsOneWidget);
    return container;
  }

  /// The server no longer has this user on the board.
  void removeMe() =>
      boards.members[boardId]!.removeWhere((m) => m.userId == 'user-1');

  void announceRemoval({String of = 'user-1', String by = 'u2'}) =>
      hub.receiveMessage(boardId, by, MemberRemovedMessage(of));

  void expectHome(ProviderContainer container, {String message = goneMessage}) {
    expect(currentLocation(container), AppRoutes.home);
    expect(find.byType(DrawingCanvas), findsNothing);
    expect(find.text(message), findsOneWidget);
    expect(hub.channelOf('user-1').closed, isTrue);
  }

  void expectStillInRoom() {
    expect(find.byType(DrawingCanvas), findsOneWidget);
    expect(find.text(goneMessage), findsNothing);
    expect(hub.channelOf('user-1').closed, isFalse);
  }

  Future<void> joinVoice(WidgetTester tester) async {
    await tester.tap(find.text('انضم إلى الصوت'));
    await tester.pumpAndSettle();
    expect(voice.rooms.last.connected, isTrue);
  }

  group('the removed member', () {
    testWidgets('leaves the channel and voice, and is told at home', (
      tester,
    ) async {
      final container = await openRoom(tester);
      await joinVoice(tester);

      removeMe();
      announceRemoval();
      await tester.pumpAndSettle();

      expectHome(container);
      expect(voice.rooms.last.disposed, isTrue);
      expect(find.text(title), findsNothing, reason: 'not in "my boards"');
    });

    testWidgets('is told in English too', (tester) async {
      final container = await openRoom(tester, locale: const Locale('en'));
      removeMe();
      announceRemoval();
      await tester.pumpAndSettle();
      expectHome(container, message: "You're no longer a member of “$title”.");
    });

    testWidgets('goes home from an open sheet or dialog as well', (
      tester,
    ) async {
      final container = await openRoom(tester);
      await tester.tap(find.byTooltip('خيارات اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إدارة الأعضاء'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('خيارات عمر'), findsOneWidget);

      removeMe();
      announceRemoval();
      await tester.pumpAndSettle();
      expectHome(container);
      expect(find.byTooltip('خيارات عمر'), findsNothing);
    });

    testWidgets('keeps unsaved strokes as a draft', (tester) async {
      final container = await openRoom(tester);
      await tester.dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)),
        const Offset(80, 40),
      );
      await tester.pump();

      removeMe();
      announceRemoval();
      await tester.pumpAndSettle();
      expectHome(container);
      expect(drafts.drafts.values.single, hasLength(1));
    });

    testWidgets('stays when the message is not true', (tester) async {
      await openRoom(tester);
      final reads = boards.fetchRoomCalls;
      // Omar is not even an admin.
      announceRemoval(by: 'u3');
      await tester.pumpAndSettle();
      expect(boards.fetchRoomCalls, reads + 1, reason: 'the server is asked');
      expectStillInRoom();
    });

    testWidgets('asks again when the server could not be reached', (
      tester,
    ) async {
      final container = await openRoom(tester);
      removeMe();
      boards.fetchRoomFailure = BoardFailure.network;
      announceRemoval();
      await tester.pump();
      await tester.pump();
      expectStillInRoom();

      boards.fetchRoomFailure = null;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expectHome(container);
    });

    testWidgets('is found out when the channel reconnects', (tester) async {
      final container = await openRoom(tester);
      // Removed while offline: the message never arrives.
      final channel = hub.channelOf('user-1');
      boards.fetchRoomFailure = BoardFailure.network;
      channel.disconnect();
      await tester.pump();
      await tester.pump();
      removeMe();
      expectStillInRoom();

      boards.fetchRoomFailure = null;
      channel.connect();
      await tester.pumpAndSettle();
      expectHome(container);
    });

    testWidgets('is found out when the app comes back', (tester) async {
      final container = await openRoom(tester);
      final reads = boards.fetchRoomCalls;

      // Only a glance at the notification shade: nothing to check.
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(boards.fetchRoomCalls, reads);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      removeMe();
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expectHome(container);
    });

    testWidgets('is found out when voice drops them', (tester) async {
      final container = await openRoom(tester);
      await joinVoice(tester);
      removeMe();
      voice.rooms.last.emit(
        const VoiceRoomDisconnected(canRetry: false, removed: true),
      );
      await tester.pumpAndSettle();
      expectHome(container);
      expect(voice.tokens.requests, hasLength(1), reason: 'no rejoining');
    });
  });

  testWidgets('leaving on purpose says nothing about being removed', (
    tester,
  ) async {
    final container = await openRoom(tester);
    await tester.tap(find.byTooltip('خيارات اللوحة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مغادرة اللوحة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مغادرة'));
    await tester.pumpAndSettle();

    expect(boards.leaveCalls, [boardId]);
    expect(currentLocation(container), AppRoutes.home);
    expect(find.text(goneMessage), findsNothing);
    // The others, and this user's other devices, hear about it.
    expect(hub.sentPayloads(LiveEvent.memberRemoved).single['m'], 'user-1');
  });

  group('the admin', () {
    Future<void> removeOmar(WidgetTester tester) async {
      await tester.tap(find.byTooltip('خيارات اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إدارة الأعضاء'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('خيارات عمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إزالة من اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'إزالة'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('tells the room and drops the member from voice', (
      tester,
    ) async {
      await openRoom(tester);
      await removeOmar(tester);
      await tester.pumpAndSettle();

      expect(boards.removeCalls, ['u3']);
      // Right away, with the sheet still open.
      expect(hub.sentPayloads(LiveEvent.memberRemoved).single['m'], 'u3');
      expect(voice.tokens.kicks, [(boardId: boardId, userId: 'u3')]);
    });

    testWidgets('does so after closing the sheet early', (tester) async {
      boards.removeGate = Completer();
      await openRoom(tester);
      await removeOmar(tester);
      // Tap above the sheet.
      await tester.tapAt(const Offset(180, 40));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byTooltip('خيارات ليلى'), findsNothing);
      expect(voice.tokens.kicks, isEmpty, reason: 'not removed yet');

      boards.removeGate!.complete();
      await tester.pumpAndSettle();
      expect(hub.sentPayloads(LiveEvent.memberRemoved).single['m'], 'u3');
      expect(voice.tokens.kicks, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed kick is tried again', (tester) async {
      voice.tokens.kickFailures.add(VoiceFailure.network);
      await openRoom(tester);
      await removeOmar(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(voice.tokens.kicks, hasLength(2));
    });

    testWidgets('a removal that failed tells nobody', (tester) async {
      boards.memberActionFailure = BoardFailure.notAdmin;
      await openRoom(tester);
      await removeOmar(tester);
      await tester.pumpAndSettle();
      expect(hub.sentPayloads(LiveEvent.memberRemoved), isEmpty);
      expect(voice.tokens.kicks, isEmpty);
    });

    testWidgets('public boards have no voice to leave', (tester) async {
      await openRoom(tester, visibility: BoardVisibility.public);
      await removeOmar(tester);
      await tester.pumpAndSettle();
      expect(hub.sentPayloads(LiveEvent.memberRemoved), hasLength(1));
      expect(voice.tokens.kicks, isEmpty);
    });
  });

  testWidgets('the others see the member go', (tester) async {
    final semantics = tester.ensureSemantics();
    await openRoom(tester);
    expect(find.bySemanticsLabel('عمر، ليس في الغرفة'), findsOneWidget);
    boards.members[boardId]!.removeWhere((m) => m.userId == 'u3');
    announceRemoval(of: 'u3');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('عمر، ليس في الغرفة'), findsNothing);
    expectStillInRoom();
    semantics.dispose();
  });
}
