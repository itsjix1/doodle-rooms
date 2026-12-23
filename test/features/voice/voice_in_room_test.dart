import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/challenge/presentation/drawing_view.dart';
import 'package:doodle_rooms/features/challenge/presentation/picking_view.dart';
import 'package:doodle_rooms/features/challenge/presentation/reveal_view.dart';
import 'package:doodle_rooms/features/canvas/presentation/paper_drawing.dart';
import 'package:doodle_rooms/features/challenge/presentation/round_drawings.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// Voice belongs to the room: it stays connected through every phase of a
/// challenge, between rounds and after the members finish the board, and only
/// ends when the member leaves the room, the board expires, or they are
/// removed.
void main() {
  late FakeBoardsRepository boards;
  late FakeChallengeServer server;
  late FakeChallengeBoard challenge;
  late FakeRealtimeHub hub;
  late FakeVoice voice;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);

  void setUpBoard(ChallengeOptions options) {
    boards = FakeBoardsRepository();
    server = FakeChallengeServer();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
    boardId = boards
        .addBoard(
          type: BoardType.challenge,
          visibility: BoardVisibility.private,
          boardMembers: [FakeBoardsRepository.me, laila],
        )
        .id;
    challenge = server.addBoard(
      boardId,
      members: () => {for (final m in boards.members[boardId]!) m.userId},
      admins: () => {
        for (final m in boards.members[boardId]!)
          if (m.isAdmin) m.userId,
      },
      options: options,
      isPrivate: true,
    );
  }

  Future<ProviderContainer> openRoom(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      challenge: server,
      realtime: hub,
      voice: voice,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> joinVoice(WidgetTester tester) async {
    await tester.tap(find.text('انضم إلى الصوت'));
    await tester.pumpAndSettle();
    expect(voice.rooms.rooms, hasLength(1));
    expect(voice.rooms.last.connected, isTrue);
  }

  /// Still the one voice room, still connected.
  void expectVoiceKept() {
    expect(voice.rooms.rooms, hasLength(1));
    expect(voice.rooms.last.connected, isTrue);
    expect(voice.rooms.last.disposed, isFalse);
    expect(voice.tokens.requests, hasLength(1));
  }

  Future<void> reveal(WidgetTester tester) async {
    await tester.pump(
      challenge.round.endsAt!.difference(server.now) +
          const Duration(seconds: 5),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RevealView), findsOneWidget);
  }

  for (final (name, options) in [
    ('team', const ChallengeOptions(minutes: 5)),
    ('versus', const ChallengeOptions(mode: ChallengeMode.versus, minutes: 5)),
  ]) {
    testWidgets('voice stays on through a whole $name round and the next', (
      tester,
    ) async {
      setUpBoard(options);
      final container = await openRoom(tester);
      expect(find.byType(PickingView), findsOneWidget);
      await joinVoice(tester);

      await tapText(tester, 'ابدأ الآن');
      expect(find.byType(DrawingView), findsOneWidget);
      expectVoiceKept();
      await tester.dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)),
        const Offset(80, 40),
      );
      await tester.pump();
      challenge.seedStrokes('u2', [testStroke('s1')]);

      await reveal(tester);
      expectVoiceKept();

      // A drawing opened full screen, and closed again.
      await tester.tap(find.byType(PaperDrawing).first);
      await tester.pumpAndSettle();
      expect(find.byType(DrawingViewer), findsOneWidget);
      expectVoiceKept();
      Navigator.of(tester.element(find.byType(DrawingViewer))).pop();
      await tester.pumpAndSettle();
      expectVoiceKept();

      if (options.mode == ChallengeMode.versus) {
        await tapText(tester, 'امنح وساماً');
        await tapText(tester, 'أجمل ألوان');
        expectVoiceKept();
      }

      await tapText(tester, 'جولة جديدة');
      await tapText(tester, 'افتح الجولة 2');
      expect(find.byType(PickingView), findsOneWidget);
      expectVoiceKept();

      // Leaving the room is what ends it.
      container.read(routerProvider).go(AppRoutes.home);
      await tester.pumpAndSettle();
      expect(voice.rooms.last.connected, isFalse);
      expect(voice.rooms.last.disposed, isTrue);
    });
  }

  group('voice ends with the room', () {
    setUp(() => setUpBoard(const ChallengeOptions(minutes: 5)));

    testWidgets('not when the members finish the board', (tester) async {
      await openRoom(tester);
      await joinVoice(tester);
      boards.finishBoard(boardId);
      hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
      await tester.pumpAndSettle();
      expectVoiceKept();
    });

    testWidgets('when the board expires', (tester) async {
      await openRoom(tester);
      await joinVoice(tester);
      boards.finishBoard(boardId, status: BoardStatus.expired);
      hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
      await tester.pumpAndSettle();
      expect(voice.rooms.last.connected, isFalse);
      expect(voice.rooms.last.disposed, isTrue);
    });

    testWidgets('when this member is removed', (tester) async {
      final container = await openRoom(tester);
      await joinVoice(tester);
      boards.members[boardId]!.removeWhere((m) => m.userId == 'user-1');
      hub.receiveMessage(boardId, 'u2', const MemberRemovedMessage('user-1'));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(voice.rooms.last.connected, isFalse);
      expect(voice.rooms.last.disposed, isTrue);
    });

    testWidgets('not when another member leaves', (tester) async {
      await openRoom(tester);
      await joinVoice(tester);
      boards.members[boardId]!.removeWhere((m) => m.userId == 'u2');
      hub.receiveMessage(boardId, 'u2', const MemberRemovedMessage('u2'));
      await tester.pumpAndSettle();
      expectVoiceKept();
    });
  });
}
