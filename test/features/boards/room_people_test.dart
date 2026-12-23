import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/application/live_providers.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/live/presentation/live_diagnostics_sheet.dart';
import 'package:doodle_rooms/features/voice/presentation/voice_panel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// Who is in the room, who is away and who left the board: in the members
/// row, in the voice panel, and in the hidden diagnostics.
void main() {
  late FakeBoardsRepository boards;
  late FakeRealtimeHub hub;
  late FakeVoice voice;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 90);
  final omar = FakeBoardsRepository.member('u3', 'عمر', minutesAgo: 3);

  const lailaHere = {
    'user_id': 'u2',
    'display_name': 'ليلى',
    'avatar_color': '#F07C9B',
  };
  const omarHere = {
    'user_id': 'u3',
    'display_name': 'عمر',
    'avatar_color': '#B9AEF5',
  };

  setUp(() {
    boards = FakeBoardsRepository();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
  });

  Future<ProviderContainer> openRoom(WidgetTester tester) async {
    boardId = boards
        .addBoard(
          title: 'قطط في الفضاء',
          visibility: BoardVisibility.private,
          boardMembers: [FakeBoardsRepository.me, laila, omar],
        )
        .id;
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      realtime: hub,
      voice: voice,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DrawingCanvas), findsOneWidget);
    return container;
  }

  Finder label(String text) => find.bySemanticsLabel(text);

  /// [userId] leaves the board on their own device.
  Future<void> leaveBoard(WidgetTester tester, String userId) async {
    boards.members[boardId]!.removeWhere((m) => m.userId == userId);
    hub
      ..setRemotePresence(boardId, [
        if (userId != 'u2') lailaHere,
        if (userId != 'u3') omarHere,
      ])
      ..receiveMessage(boardId, userId, MemberRemovedMessage(userId));
    await tester.pumpAndSettle();
  }

  group('members row', () {
    testWidgets('in the room, away, and back', (tester) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      hub.setRemotePresence(boardId, [lailaHere, omarHere]);
      await tester.pump();
      expect(label('ليلى، في الغرفة'), findsOneWidget);
      expect(label('عمر، في الغرفة'), findsOneWidget);

      // Laila closes the app: still on the board, greyed.
      hub.setRemotePresence(boardId, [omarHere]);
      await tester.pump();
      expect(label('ليلى، ليس في الغرفة'), findsOneWidget);
      expect(label('عمر، في الغرفة'), findsOneWidget);
      final greyed = tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is MemberAvatar && w.member.userId == 'u2',
          ),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(greyed.opacity, lessThan(1));
      expect(find.textContaining('غادر'), findsNothing);

      hub.setRemotePresence(boardId, [lailaHere, omarHere]);
      await tester.pump();
      expect(label('ليلى، في الغرفة'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a member who left the board is removed, with a message', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      hub.setRemotePresence(boardId, [lailaHere, omarHere]);
      await tester.pump();

      await leaveBoard(tester, 'u3');
      expect(find.text('عمر غادر'), findsOneWidget);
      expect(label('عمر، في الغرفة'), findsNothing);
      expect(label('عمر، ليس في الغرفة'), findsNothing);
      expect(label('ليلى، في الغرفة'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('in English too', (tester) async {
      boardId = boards
          .addBoard(
            title: 'Cats in space',
            visibility: BoardVisibility.private,
            boardMembers: [FakeBoardsRepository.me, laila, omar],
          )
          .id;
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        realtime: hub,
        voice: voice,
        locale: const Locale('en'),
      );
      unawaited(
        container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
      );
      await tester.pumpAndSettle();
      await leaveBoard(tester, 'u2');
      expect(find.text('ليلى left'), findsOneWidget);
    });

    testWidgets('others are greyed once this device lost the room', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      hub.setRemotePresence(boardId, [lailaHere, omarHere]);
      await tester.pump();

      hub.channelOf('user-1').disconnect();
      await tester.pump(const Duration(seconds: 2));
      // A short drop: still shown as they were.
      expect(label('ليلى، في الغرفة'), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
      expect(label('ليلى، ليس في الغرفة'), findsOneWidget);
      expect(label('عمر، ليس في الغرفة'), findsOneWidget);
      expect(label('سارة، مشرف، في الغرفة'), findsOneWidget);

      hub.channelOf('user-1').connect();
      await tester.pump();
      expect(label('ليلى، في الغرفة'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('going to the background takes this user out of the room', (
      tester,
    ) async {
      await openRoom(tester);
      final channel = hub.channelOf('user-1');
      expect(channel.tracked, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(channel.tracked, isFalse);
      expect(channel.joined, isTrue, reason: 'still gets what is drawn');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(channel.tracked, isTrue);
    });
  });

  group('voice panel', () {
    Future<void> openPanel(WidgetTester tester) async {
      await tester.tap(find.text('انضم إلى الصوت'));
      await tester.pumpAndSettle();
      voice.rooms.last
        ..addRemote('u2', 'ليلى')
        ..addRemote('u3', 'عمر');
      await tester.pump();
      await tester.tap(find.byTooltip('إعدادات الصوت'));
      await tester.pumpAndSettle();
      expect(find.byType(VoicePanel), findsOneWidget);
    }

    Finder inPanel(Finder finder) =>
        find.descendant(of: find.byType(VoicePanel), matching: finder);

    /// What a screen reader says for [name]'s tile in the panel.
    String? spokenName(WidgetTester tester, String name) =>
        tester.widget<Text>(inPanel(find.text(name))).semanticsLabel;

    testWidgets('greys who is away, and leaves out who left the board', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      hub.setRemotePresence(boardId, [lailaHere, omarHere]);
      await tester.pump();
      await openPanel(tester);
      expect(inPanel(find.text('ليلى')), findsOneWidget);
      expect(inPanel(find.text('عمر')), findsOneWidget);
      expect(spokenName(tester, 'ليلى'), isNull);

      hub.setRemotePresence(boardId, [omarHere]);
      await tester.pumpAndSettle();
      expect(spokenName(tester, 'ليلى'), 'ليلى، ليس في الغرفة');
      final avatar = tester.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: inPanel(find.text('ل')),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(avatar.opacity, lessThan(1));
      expect(spokenName(tester, 'عمر'), isNull);

      // Omar left the board; the voice service has not dropped him yet.
      await leaveBoard(tester, 'u3');
      expect(inPanel(find.text('عمر')), findsNothing);
      expect(inPanel(find.text('ليلى')), findsOneWidget);
      semantics.dispose();
    });
  });

  group('diagnostics', () {
    testWidgets('a long press on the room code shows them, without names', (
      tester,
    ) async {
      final container = await openRoom(tester);
      hub.setRemotePresence(boardId, [lailaHere]);
      await tester.pump();
      // The fake channel does not report; play what the real one records.
      container.read(liveDiagnosticsProvider).of(boardId)
        ..channelState(ChannelState.joining)
        ..channelState(ChannelState.joined)
        ..error('Unauthorized: token eyJhbGciOi.eyJzdWIiOiJ4In0.c2lnbmF0dXJl')
        ..sentEvent('stroke_begin')
        ..sentEvent('stroke_points')
        ..sentEvent('stroke_points')
        ..receivedEvent('cursor')
        ..presence({'user-1', 'u2'})
        ..gap()
        ..repairAsked()
        ..repairAsked()
        ..repairAnswered();

      await tester.longPress(find.text('ABC-234').first);
      await tester.pumpAndSettle();
      expect(find.byType(LiveDiagnosticsSheet), findsOneWidget);
      // High enough for every line.
      tester.view.physicalSize = Size(
        tester.view.physicalSize.width,
        2400 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpAndSettle();
      expect(find.text('تشخيص الاتصال'), findsOneWidget);
      expect(find.text('joined · room: connected'), findsOneWidget);
      expect(find.text('1 / 0'), findsOneWidget);
      expect(find.text('stroke_begin 1 · stroke_points 2'), findsOneWidget);
      expect(find.textContaining('cursor 1'), findsOneWidget);
      expect(
        find.text('channel 2: M1 (me), M2\nroom 2: M1 (me), M2'),
        findsOneWidget,
      );
      expect(find.textContaining('[token]'), findsOneWidget);
      expect(find.text('1 / 2 / 1'), findsOneWidget);
      // Lost and joined again while the sheet is open; it says why.
      container.read(liveDiagnosticsProvider).of(boardId)
        ..error('too many messages per second')
        ..channelState(ChannelState.errored)
        ..channelState(ChannelState.joined);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('too many messages'), findsWidgets);
      expect(find.textContaining('(3 / 1)'), findsOneWidget);
      // No names, no tokens.
      final sheet = find.byType(LiveDiagnosticsSheet);
      for (final secret in ['ليلى', 'سارة', 'eyJ', 'u2', 'user-1']) {
        expect(
          find.descendant(of: sheet, matching: find.textContaining(secret)),
          findsNothing,
          reason: secret,
        );
      }

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.text('نسخ'));
      await tester.pumpAndSettle();
      expect(find.text('نُسخ التشخيص'), findsOneWidget);
      expect(copied, contains('stroke_points 2'));
      for (final secret in ['ليلى', 'سارة', 'eyJ', 'u2', 'user-1']) {
        expect(copied, isNot(contains(secret)), reason: secret);
      }
    });
  });
}
