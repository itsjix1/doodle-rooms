import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/presentation/board_room_screen.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/finish_vote_widgets.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/challenge/presentation/drawing_view.dart';
import 'package:doodle_rooms/features/challenge/presentation/picking_view.dart';
import 'package:doodle_rooms/features/challenge/presentation/reveal_view.dart';
import 'package:doodle_rooms/features/canvas/presentation/paper_drawing.dart';
import 'package:doodle_rooms/features/challenge/presentation/round_drawings.dart';
import 'package:doodle_rooms/features/challenge/presentation/rounds_view.dart';
import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/application/live_providers.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/voice/data/voice_room.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:doodle_rooms/features/voice/presentation/voice_strip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// The room session (live channel, presence and voice) belongs to the room
/// for as long as the member is in it, whatever the room shows.
///
/// These run the app with its own router, room screen and live channel
/// ([SupabaseBoardChannel]). Only the network is faked: the Realtime server,
/// the database calls and LiveKit.
void main() {
  late FakeBoardsRepository boards;
  late FakeChallengeServer server;
  late FakeChallengeBoard challenge;
  late FakeRealtimeServer realtime;
  late FakeVoice voice;
  late String boardId;

  /// The other member's phone.
  late BoardChannel laila;
  late ProviderContainer container;
  late LiveDiagnostics diagnostics;

  void setUpBoard(
    BoardType type, {
    ChallengeOptions options = const ChallengeOptions(minutes: 5),
    BoardVisibility visibility = BoardVisibility.private,
    BoardStatus status = BoardStatus.active,
  }) {
    boards = FakeBoardsRepository();
    server = FakeChallengeServer();
    realtime = FakeRealtimeServer();
    voice = FakeVoice();
    boardId = boards
        .addBoard(
          type: type,
          visibility: visibility,
          status: status,
          boardMembers: [
            FakeBoardsRepository.me,
            FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5),
          ],
        )
        .id;
    realtime.members[boardId] = {'user-1', 'u2'};
    challenge = server.addBoard(
      boardId,
      members: () => {for (final m in boards.members[boardId]!) m.userId},
      admins: () => {'user-1'},
      options: options,
    );
    laila = realtime.channels(boardId: boardId, userId: 'u2')
      ..join(
        BoardChannelHandlers(
          onStatus: (_) {},
          onBroadcast: (_, _) {},
          onPresence: (_) {},
        ),
        {'user_id': 'u2'},
      );
  }

  void lailaSays(LiveMessage message) {
    final envelope = LiveEnvelope('u2', message);
    laila.send(envelope.event, envelope.toPayload()).ignore();
  }

  Future<void> openRoom(WidgetTester tester) async {
    container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      challenge: server,
      transport: realtime,
      voice: voice,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    diagnostics = container.read(liveDiagnosticsProvider).of(boardId);
  }

  Future<void> joinVoice(WidgetTester tester) async {
    await tester.tap(find.text('انضم إلى الصوت'));
    await tester.pumpAndSettle();
    expect(voice.rooms.last.connected, isTrue);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  bool shownOnline(WidgetTester tester, String userId) => tester
      .widgetList<MemberAvatar>(find.byType(MemberAvatar))
      .where((a) => a.member.userId == userId && a.online != null)
      .single
      .online!;

  /// Joined once and never left, on the same channel and voice room.
  void expectSessionKept() {
    expect(diagnostics.state, ChannelState.joined);
    expect(diagnostics.joins, 1);
    expect(realtime.client('user-1').opened, 1);
    expect(realtime.client('user-1').joinedOn('board:$boardId'), isNotNull);
    expect(voice.rooms.rooms, hasLength(1));
    expect(voice.rooms.last.connected, isTrue);
    expect(voice.rooms.last.disposed, isFalse);
  }

  void expectSessionShown(WidgetTester tester) {
    expectSessionKept();
    expect(find.byType(VoiceStrip), findsOneWidget);
    expect(find.byType(MicButton), findsOneWidget);
    expect(shownOnline(tester, 'user-1'), isTrue);
    expect(shownOnline(tester, 'u2'), isTrue);
  }

  void expectSessionEnded() {
    expect(realtime.client('user-1').joinedOn('board:$boardId'), isNull);
    expect(voice.rooms.last.connected, isFalse);
    expect(voice.rooms.last.disposed, isTrue);
  }

  Future<void> startRound(WidgetTester tester) async {
    await tapText(tester, 'ابدأ الآن');
    expect(find.byType(DrawingView), findsOneWidget);
  }

  Future<void> draw(WidgetTester tester) async {
    await tester.dragFrom(
      tester.getCenter(find.byType(DrawingCanvas)),
      const Offset(80, 40),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> reveal(WidgetTester tester) async {
    await tester.pump(
      challenge.round.endsAt!.difference(server.now) +
          const Duration(seconds: 5),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RevealView), findsOneWidget);
  }

  /// The other member's vote was the last one needed.
  Future<void> finishByVote(WidgetTester tester) async {
    boards.votes[boardId] = {'user-1', 'u2'};
    boards.finishBoard(boardId);
    challenge.close();
    lailaSays(const VoteChangedMessage());
    await tester.pumpAndSettle();
    await tapText(tester, 'عرض الرسم');
    expect(find.byType(BoardFinishedBanner), findsOneWidget);
  }

  Future<void> leaveRoom(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(currentLocation(container), AppRoutes.home);
  }

  for (final mode in ChallengeMode.values) {
    testWidgets('kept through a whole ${mode.name} round, the reveal and the '
        'next round', (tester) async {
      setUpBoard(
        BoardType.challenge,
        options: ChallengeOptions(mode: mode, minutes: 5),
      );
      await openRoom(tester);
      final room = tester.state(find.byType(BoardRoomScreen));
      await joinVoice(tester);
      expectSessionShown(tester);

      await startRound(tester);
      expectSessionShown(tester);
      await draw(tester);
      challenge.seedStrokes('u2', [testStroke('s1')]);

      await reveal(tester);
      expectSessionShown(tester);

      await tester.tap(find.byType(PaperDrawing).first);
      await tester.pumpAndSettle();
      expect(find.byType(DrawingViewer), findsOneWidget);
      expectSessionKept();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expectSessionShown(tester);

      if (mode == ChallengeMode.versus) {
        await tapText(tester, 'امنح وساماً');
        await tapText(tester, 'أجمل ألوان');
        expectSessionShown(tester);
      }

      await tapText(tester, 'جولة جديدة');
      await tapText(tester, 'افتح الجولة 2');
      expect(find.byType(PickingView), findsOneWidget);
      expectSessionShown(tester);
      expect(currentLocation(container), AppRoutes.boardPath(boardId));
      expect(tester.state(find.byType(BoardRoomScreen)), same(room));

      await leaveRoom(tester);
      expectSessionEnded();
    });
  }

  group('kept when the members finish the board', () {
    testWidgets('a challenge, at the reveal', (tester) async {
      setUpBoard(BoardType.challenge);
      await openRoom(tester);
      await joinVoice(tester);
      await startRound(tester);
      await draw(tester);
      await reveal(tester);
      await finishByVote(tester);

      expect(find.byType(RoundsView), findsOneWidget);
      expect(find.text('رسمة الجميع'), findsOneWidget);
      expectSessionShown(tester);

      await tester.tap(find.byType(PaperDrawing).first);
      await tester.pumpAndSettle();
      expect(find.byType(DrawingViewer), findsOneWidget);
      expectSessionKept();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expectSessionShown(tester);

      await leaveRoom(tester);
      expectSessionEnded();
    });

    testWidgets('a challenge, while a round is drawn', (tester) async {
      setUpBoard(BoardType.challenge);
      await openRoom(tester);
      await joinVoice(tester);
      await startRound(tester);
      await finishByVote(tester);
      expect(find.byType(DrawingCanvas), findsNothing);
      expectSessionShown(tester);
    });

    testWidgets('a challenge, with this member casting the last vote', (
      tester,
    ) async {
      setUpBoard(BoardType.challenge);
      await openRoom(tester);
      await joinVoice(tester);
      boards.votes[boardId] = {'u2'};
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tapText(tester, 'التصويت لإنهاء اللوحة');
      await tapText(tester, 'صوّت');
      await tapText(tester, 'عرض الرسم');
      expect(find.byType(RoundsView), findsOneWidget);
      expectSessionShown(tester);
    });

    for (final type in [BoardType.free, BoardType.scrapbook]) {
      testWidgets('a ${type.name} board', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        await joinVoice(tester);
        await finishByVote(tester);
        expectSessionShown(tester);

        // Nothing can be drawn, or is told to the others, any more.
        final sent = realtime.eventsFrom('user-1').length;
        await draw(tester);
        await tester.pumpAndSettle();
        expect(realtime.eventsFrom('user-1'), hasLength(sent));

        await leaveRoom(tester);
        expectSessionEnded();
      });

      testWidgets('strokes of the others that cannot be saved any more go away '
          'on a ${type.name} board', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        lailaSays(
          StrokesAddMessage([
            testStroke('0b7f5a52-9d3c-4d7e-8a51-2f4b8c9d1e61'),
          ]),
        );
        await tester.pumpAndSettle();
        final canvas = tester
            .widget<DrawingCanvas>(find.byType(DrawingCanvas))
            .controller;
        expect(canvas.document.remoteCount, 1);
        await finishByVote(tester);
        expect(canvas.document.remoteCount, 0);
        lailaSays(
          StrokesAddMessage([
            testStroke('0b7f5a52-9d3c-4d7e-8a51-2f4b8c9d1e62'),
          ]),
        );
        await tester.pumpAndSettle();
        expect(canvas.document.remoteCount, 0);
      });
    }

    for (final type in BoardType.values) {
      testWidgets('who is in the room stays up to date on a finished '
          '${type.name} board', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        await finishByVote(tester);
        expect(shownOnline(tester, 'u2'), isTrue);
        await laila.close();
        await tester.pumpAndSettle();
        expect(shownOnline(tester, 'u2'), isFalse);
      });

      testWidgets('a lost connection comes back on a finished ${type.name} '
          'board', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        await joinVoice(tester);
        await finishByVote(tester);
        realtime
            .client('user-1')
            .dropConnection(back: const Duration(seconds: 2));
        voice.rooms.last.emit(const VoiceRoomDisconnected(canRetry: true));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(diagnostics.state, ChannelState.joined);
        expect(diagnostics.joins, 2);
        expect(voice.rooms.rooms, hasLength(2));
        expect(voice.rooms.last.connected, isTrue);
        expect(shownOnline(tester, 'u2'), isTrue);
      });
    }

    testWidgets('until the server gives no more voice for it', (tester) async {
      setUpBoard(BoardType.challenge);
      await openRoom(tester);
      await joinVoice(tester);
      await finishByVote(tester);
      await tester.tap(find.byType(LeaveVoiceButton));
      await tester.pumpAndSettle();
      voice.tokens.failure = VoiceFailure.boardClosed;
      await tester.tap(find.text('انضم إلى الصوت'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(VoiceStrip), findsNothing);
      // The rest of the room stays.
      expect(diagnostics.state, ChannelState.joined);
      expect(shownOnline(tester, 'u2'), isTrue);
    });
  });

  group('ends', () {
    for (final type in BoardType.values) {
      testWidgets('when this member is removed from a finished ${type.name} '
          'board', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        await joinVoice(tester);
        await finishByVote(tester);
        boards.members[boardId]!.removeWhere((m) => m.userId == 'user-1');
        lailaSays(const MemberRemovedMessage('user-1'));
        await tester.pumpAndSettle();
        expect(currentLocation(container), AppRoutes.home);
        expectSessionEnded();
      });

      testWidgets('when a ${type.name} board expires', (tester) async {
        setUpBoard(type);
        await openRoom(tester);
        await joinVoice(tester);
        boards.finishBoard(boardId, status: BoardStatus.expired);
        challenge.close();
        lailaSays(const VoteChangedMessage());
        await tester.pumpAndSettle();
        expect(find.byType(VoiceStrip), findsNothing);
        expectSessionEnded();
      });
    }
  });

  for (final type in BoardType.values) {
    testWidgets('a finished ${type.name} board opened later has no session', (
      tester,
    ) async {
      setUpBoard(type, status: BoardStatus.finished);
      challenge.close();
      await openRoom(tester);
      expect(find.byType(BoardFinishedBanner), findsOneWidget);
      expect(find.byType(VoiceStrip), findsNothing);
      expect(realtime.client('user-1').opened, 0);
      expect(voice.rooms.rooms, isEmpty);
    });
  }

  testWidgets('a public board has no voice after it finishes either', (
    tester,
  ) async {
    setUpBoard(BoardType.free, visibility: BoardVisibility.public);
    await openRoom(tester);
    await finishByVote(tester);
    expect(find.byType(VoiceStrip), findsNothing);
    expect(diagnostics.state, ChannelState.joined);
    expect(shownOnline(tester, 'u2'), isTrue);
  });
}
