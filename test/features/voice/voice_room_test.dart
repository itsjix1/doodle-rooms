import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/voice/data/mic_permission.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:doodle_rooms/features/voice/presentation/voice_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeBoardsRepository boards;
  late FakeRealtimeHub hub;
  late FakeVoice voice;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);

  setUp(() {
    boards = FakeBoardsRepository();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
  });

  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    BoardVisibility visibility = BoardVisibility.private,
    Locale? locale,
  }) async {
    final board = boards.addBoard(
      boardMembers: [FakeBoardsRepository.me, laila],
      visibility: visibility,
    );
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      realtime: hub,
      voice: voice,
      locale: locale,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(board.id)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> join(WidgetTester tester) async {
    await tester.tap(find.text('انضم إلى الصوت'));
    await tester.pumpAndSettle();
  }

  testWidgets('a public room says voice is for private rooms', (tester) async {
    await openRoom(tester, visibility: BoardVisibility.public);

    expect(find.text('الصوت متاح في الغرف الخاصة فقط'), findsOneWidget);
    expect(find.text('انضم إلى الصوت'), findsNothing);
    expect(find.text('2 من 4'), findsNothing, reason: 'the note has the room');
    expect(voice.tokens.requests, isEmpty);
    expect(voice.rooms.rooms, isEmpty);
  });

  testWidgets('a public room says it in English too', (tester) async {
    await openRoom(
      tester,
      visibility: BoardVisibility.public,
      locale: const Locale('en'),
    );
    expect(
      find.text('Voice is available in private rooms only'),
      findsOneWidget,
    );
  });

  testWidgets('joins voice with the microphone off', (tester) async {
    await openRoom(tester);
    expect(voice.tokens.requests, isEmpty, reason: 'only when asked');

    await join(tester);
    expect(voice.tokens.requests, hasLength(1));
    expect(voice.rooms.last.connected, isTrue);
    expect(voice.rooms.last.micEnabled, isFalse);
    expect(voice.permission.requests, 0);
    expect(find.byTooltip('تشغيل الميكروفون'), findsOneWidget);
    expect(find.byTooltip('كتم كل الأصوات'), findsOneWidget);
    expect(find.byTooltip('مغادرة الصوت'), findsOneWidget);
  });

  testWidgets('turning the microphone on asks for the permission', (
    tester,
  ) async {
    await openRoom(tester);
    await join(tester);

    await tester.tap(find.byTooltip('تشغيل الميكروفون'));
    await tester.pumpAndSettle();
    expect(voice.permission.requests, 1);
    expect(voice.rooms.last.micEnabled, isTrue);
    expect(find.byTooltip('إيقاف الميكروفون'), findsOneWidget);
  });

  testWidgets('a refused permission explains and links to the settings', (
    tester,
  ) async {
    await openRoom(tester);
    await join(tester);
    voice.permission.result = MicPermissionResult.permanentlyDenied;

    await tester.tap(find.byTooltip('تشغيل الميكروفون'));
    await tester.pumpAndSettle();
    expect(find.text('نحتاج إلى إذن الميكروفون'), findsOneWidget);
    expect(voice.rooms.last.micEnabled, isFalse);

    await tester.tap(find.text('فتح الإعدادات'));
    await tester.pumpAndSettle();
    expect(voice.permission.settingsOpened, 1);
    expect(find.text('نحتاج إلى إذن الميكروفون'), findsNothing);
  });

  testWidgets('a speaking member gets a ring', (tester) async {
    final semantics = tester.ensureSemantics();
    await openRoom(tester);
    await join(tester);

    voice.rooms.last.addRemote('u2', 'ليلى');
    voice.rooms.last.setSpeaking('u2', true);
    await tester.pump();
    expect(find.bySemanticsLabel('ليلى، يتحدث'), findsOneWidget);

    voice.rooms.last.setSpeaking('u2', false);
    await tester.pump();
    expect(find.bySemanticsLabel('ليلى، يتحدث'), findsNothing);
    semantics.dispose();
  });

  testWidgets('the panel sets volumes and mutes locally', (tester) async {
    await openRoom(tester);
    await join(tester);
    voice.rooms.last.addRemote('u2', 'ليلى');
    await tester.pump();

    await tester.tap(find.byTooltip('إعدادات الصوت'));
    await tester.pumpAndSettle();
    expect(find.byType(VoicePanel), findsOneWidget);
    expect(find.text('سارة (أنت)'), findsOneWidget);
    expect(find.text('ليلى'), findsWidgets);
    expect(find.text('الكتم وتغيير الصوت يؤثران عليك فقط'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget, reason: 'not for yourself');

    // Right to left in Arabic: towards the right is quieter.
    await tester.drag(find.byType(Slider), const Offset(2000, 0));
    await tester.pumpAndSettle();
    expect(voice.rooms.last.volumes['u2'], 0);
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(find.byTooltip('كتم ليلى لديك'));
    await tester.pumpAndSettle();
    expect(find.text('مكتوم لديك'), findsOneWidget);
    expect(find.byTooltip('إلغاء كتم ليلى'), findsOneWidget);

    // Leaving voice from the panel closes it.
    await tester.tap(
      find.descendant(
        of: find.byType(VoicePanel),
        matching: find.byTooltip('مغادرة الصوت'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VoicePanel), findsNothing);
    expect(voice.rooms.last.disposed, isTrue);
    expect(find.text('انضم إلى الصوت'), findsOneWidget);
  });

  testWidgets('a refused join says why', (tester) async {
    await openRoom(tester);
    voice.tokens.failure = VoiceFailure.rateLimited;

    await join(tester);
    expect(
      find.text('محاولات كثيرة. انتظر دقيقة ثم حاول مجددًا.'),
      findsOneWidget,
    );
    expect(find.text('انضم إلى الصوت'), findsOneWidget);
  });

  testWidgets('leaving the room leaves voice', (tester) async {
    final container = await openRoom(tester);
    await join(tester);
    final room = voice.rooms.last;

    container.read(routerProvider).pop();
    await tester.pumpAndSettle();
    expect(room.disposed, isTrue);
  });

  testWidgets('a minute in the background drops voice; it can be rejoined', (
    tester,
  ) async {
    await openRoom(tester);
    await join(tester);
    final room = voice.rooms.last;

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(seconds: 61));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(room.disposed, isTrue);
    expect(find.text('توقف الصوت أثناء غيابك'), findsOneWidget);
    expect(find.text('العودة إلى الصوت'), findsWidgets);

    await tester.tap(find.widgetWithText(TextButton, 'العودة إلى الصوت'));
    await tester.pumpAndSettle();
    expect(voice.rooms.rooms, hasLength(2));
    expect(voice.rooms.last.connected, isTrue);
    expect(find.text('توقف الصوت أثناء غيابك'), findsNothing);
  });
}
