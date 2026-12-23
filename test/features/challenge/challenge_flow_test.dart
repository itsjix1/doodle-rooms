import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/widgets/coach_marks.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/room_canvas_widgets.dart';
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
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/memory_room_tips_store.dart';
import '../../helpers/pump_app.dart';

const _versus = ChallengeOptions(mode: ChallengeMode.versus, minutes: 5);

void main() {
  late FakeBoardsRepository boards;
  late FakeChallengeServer server;
  late FakeChallengeBoard challenge;
  late FakeRealtimeHub hub;
  late FakeScrapbook scrapbook;
  late MemoryDraftStore drafts;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);
  final omar = FakeBoardsRepository.member('u3', 'عمر', minutesAgo: 3);

  void setUpBoard({
    ChallengeOptions options = const ChallengeOptions(minutes: 5),
    BoardVisibility visibility = BoardVisibility.private,
    bool admin = true,
    bool alone = false,
  }) {
    boards = FakeBoardsRepository();
    server = FakeChallengeServer();
    hub = FakeRealtimeHub();
    scrapbook = FakeScrapbook();
    drafts = MemoryDraftStore();
    boardId = boards
        .addBoard(
          type: BoardType.challenge,
          visibility: visibility,
          boardMembers: [
            if (admin)
              FakeBoardsRepository.me
            else
              FakeBoardsRepository.member('user-1', 'سارة', minutesAgo: 60),
            if (!alone) ...[laila, omar],
          ],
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
      isPrivate: visibility == BoardVisibility.private,
    );
  }

  setUp(setUpBoard);

  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    Locale? locale,
    MemoryRoomTipsStore? tips,
  }) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      challenge: server,
      realtime: hub,
      scrapbook: scrapbook,
      drafts: drafts,
      locale: locale,
      tips: tips,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// Another member changed something, and said so.
  Future<void> changed(WidgetTester tester) async {
    final round = challenge.round;
    hub.receiveMessage(
      boardId,
      'u2',
      RoundChangedMessage(
        RoundChange.round,
        number: round.number,
        revision: round.revision,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  Future<void> drawLine(WidgetTester tester) async {
    await tester.dragFrom(
      tester.getCenter(find.byType(DrawingCanvas)),
      const Offset(80, 40),
    );
    await tester.pump();
  }

  Future<void> start(WidgetTester tester) async {
    await tapText(tester, 'ابدأ الآن');
    expect(find.byType(DrawingView), findsOneWidget);
  }

  /// Waits until [seconds] before the end of the round.
  Future<void> goTo(WidgetTester tester, int seconds) async {
    await tester.pump(
      challenge.round.endsAt!.difference(server.now) -
          Duration(seconds: seconds),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }

  Future<void> reveal(WidgetTester tester) async {
    await goTo(tester, -5);
    await tester.pumpAndSettle();
    expect(find.byType(RevealView), findsOneWidget);
  }

  group('picking', () {
    testWidgets('shows the idea with its mood, and votes for another', (
      tester,
    ) async {
      await openRoom(tester);
      expect(find.byType(SaveDrawingButton), findsNothing);
      expect(find.byType(DrawingCanvas), findsNothing);
      expect(find.text('الجولة 1'), findsOneWidget);
      expect(find.byType(IdeaCard), findsOneWidget);
      // One idea: nothing to vote for yet.
      expect(find.text('صوّت'), findsNothing);

      await tapText(tester, 'تغيير الفكرة بالتصويت');
      await tapText(tester, 'غابة دافئة 🍄');
      await tapText(tester, 'اسحب بطاقة عشوائية');
      expect(challenge.round.candidates.last.mood, PromptMood.cozy);
      expect(find.byType(IdeaCard), findsNWidgets(2));
      expect(find.text('أضافها سارة'), findsOneWidget);

      await tap(tester, find.text('صوّت').last);
      expect(challenge.round.prompt!.mood, PromptMood.cozy);
      expect(find.text('صوتك'), findsOneWidget);
      expect(find.text('صوت واحد'), findsOneWidget);

      // Somebody else prefers the first one, twice.
      for (final id in ['u2', 'u3']) {
        await server
            .as(id)
            .vote(challenge.round.id, challenge.round.candidates.first.id);
      }
      await changed(tester);
      expect(find.text('صوتان'), findsOneWidget);
    });

    testWidgets('own ideas on private boards, up to 60 characters', (
      tester,
    ) async {
      await openRoom(tester);
      await tapText(tester, 'تغيير الفكرة بالتصويت');
      final add = find.widgetWithText(OutlinedButton, 'أضف فكرتي');
      expect(tester.widget<OutlinedButton>(add).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'ق' * 80);
      await tester.pump();
      expect(find.text('60/60'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  قطة تعزف ');
      await tester.pump();
      await tap(tester, add);
      expect(challenge.round.candidates.last.text('ar'), 'قطة تعزف');
      expect(find.text('قطة تعزف'), findsOneWidget);
      expect(find.text('فكرة خاصة 💡'), findsOneWidget);
      expect(find.text('أضافها سارة'), findsOneWidget);
    });

    testWidgets('no own ideas on public boards', (tester) async {
      setUpBoard(visibility: BoardVisibility.public);
      await openRoom(tester);
      await tapText(tester, 'تغيير الفكرة بالتصويت');
      expect(find.text('اسحب بطاقة عشوائية'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('أضف فكرتي'), findsNothing);
    });

    testWidgets('at most four ideas', (tester) async {
      for (var i = 0; i < 3; i++) {
        await server
            .as('u2')
            .addCandidate(challenge.round.id, candidateId: 'c$i');
      }
      await openRoom(tester);
      await tester.scrollUntilVisible(
        find.textContaining('وصلت هذه الجولة إلى 4 أفكار'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PickingView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('تغيير الفكرة بالتصويت'), findsNothing);
    });

    testWidgets('everyone ready starts the round', (tester) async {
      setUpBoard(admin: false);
      await openRoom(tester);
      // Only admins start it or change how it is played.
      expect(find.text('ابدأ الآن'), findsNothing);
      expect(find.byTooltip('إعدادات الجولة'), findsNothing);

      await tapText(tester, 'أنا جاهز');
      expect(challenge.round.ready, {'user-1'});
      expect(find.textContaining('الجاهزون: 1 من 3'), findsOneWidget);
      await tapText(tester, 'لست جاهزاً بعد');
      expect(challenge.round.ready, isEmpty);

      await tapText(tester, 'أنا جاهز');
      await server.as('u2').setReady(challenge.round.id, ready: true);
      await server.as('u3').setReady(challenge.round.id, ready: true);
      await changed(tester);
      expect(find.byType(DrawingView), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsOneWidget);
    });

    testWidgets('an admin alone cannot start', (tester) async {
      setUpBoard(alone: true);
      await openRoom(tester);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'ابدأ الآن'),
            )
            .onPressed,
        isNull,
      );
      expect(find.textContaining('عضوين على الأقل'), findsOneWidget);
    });

    testWidgets('an admin changes the mode and the time', (tester) async {
      await openRoom(tester);
      await tap(tester, find.byTooltip('إعدادات الجولة'));
      await tapText(tester, 'مواجهة');
      await tapText(tester, '10 دقائق');
      await tapText(tester, 'حفظ الإعدادات');
      expect(challenge.round.mode, ChallengeMode.versus);
      expect(challenge.round.minutes, 10);
      expect(find.text('مواجهة'), findsOneWidget);
      expect(find.text('10 دقائق'), findsOneWidget);
    });

    testWidgets('a refused change says why', (tester) async {
      await openRoom(tester);
      await server.as('user-1').start(challenge.round.id);
      await tapText(tester, 'تغيير الفكرة بالتصويت');
      await tester.tap(find.text('اسحب بطاقة عشوائية'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('تغيّرت الجولة قبل لحظات. هذه حالتها الآن.'),
        findsOneWidget,
      );
      expect(find.byType(DrawingView), findsOneWidget);
    });
  });

  group('a team round', () {
    testWidgets('is drawn against the clock, then celebrated', (tester) async {
      await openRoom(tester);
      await start(tester);
      expect(find.text('5:00'), findsOneWidget);
      await drawLine(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect([
        ...hub.sentPayloads(LiveEvent.strokeEnd),
        ...hub.sentPayloads(LiveEvent.strokesAdd),
      ], hasLength(1));

      await goTo(tester, 150);
      expect(find.text('2:30'), findsOneWidget);
      expect(find.text('\u200e+5 دقائق'), findsNothing);
      await goTo(tester, 0);
      expect(find.text('انتهى الوقت!'), findsOneWidget);
      expect(challenge.strokesOf(1), hasLength(1));

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('انظروا ماذا رسمتم!'), findsOneWidget);
      expect(find.byType(Confetti), findsOneWidget);
      expect(find.byType(DrawingCard), findsOneWidget);
      expect(find.text('امنح وساماً'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('five more minutes when most members want them', (
      tester,
    ) async {
      await openRoom(tester);
      await start(tester);
      final canvas = tester.getRect(find.byType(DrawingCanvas));
      await goTo(tester, 100);
      expect(find.text('\u200e+5 دقائق'), findsOneWidget);
      // Nothing moves under the pen.
      expect(tester.getRect(find.byType(DrawingCanvas)), canvas);
      await tapText(tester, '\u200e+5 دقائق');
      expect(tester.getRect(find.byType(DrawingCanvas)), canvas);
      expect(challenge.round.extensionVotes, {'user-1'});
      expect(find.text('1/3'), findsOneWidget);

      await server.as('u2').voteExtension(challenge.round.id);
      await changed(tester);
      expect(challenge.round.extended, isTrue);
      expect(find.text('\u200e+5 دقائق'), findsNothing);
      expect(find.textContaining('6:3'), findsOneWidget);
    });

    testWidgets('the clock is read out at a minute and at ten seconds', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openRoom(tester);
      await start(tester);
      expect(find.bySemanticsLabel('الوقت المتبقي: 5 د و0 ث'), findsOneWidget);
      SemanticsFinder live(String label) => find.semantics.byPredicate(
        (node) => node.label == label && node.flagsCollection.isLiveRegion,
      );
      await goTo(tester, 61);
      expect(live('بقيت دقيقة واحدة'), findsNothing);
      await goTo(tester, 60);
      expect(live('بقيت دقيقة واحدة'), findsOne);
      await goTo(tester, 11);
      expect(live('بقيت 10 ثوانٍ'), findsNothing);
      await goTo(tester, 10);
      expect(live('بقيت 10 ثوانٍ'), findsOne);
      semantics.dispose();
    });

    testWidgets('leaving the room saves what is new', (tester) async {
      final container = await openRoom(tester);
      await start(tester);
      await drawLine(tester);
      expect(challenge.strokesOf(1), isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(challenge.strokesOf(1), hasLength(1));
    });
  });

  group('a versus round', () {
    setUp(() => setUpBoard(options: _versus));

    testWidgets('is drawn alone, then revealed side by side with badges', (
      tester,
    ) async {
      await openRoom(tester);
      await start(tester);
      expect(find.text('لا يرى رسمتك أحد قبل الكشف.'), findsOneWidget);
      hub.receiveMessage(boardId, 'u2', const DrawingPresenceMessage(1));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('جارٍ الرسم: ليلى…'), findsOneWidget);

      await drawLine(tester);
      expect(hub.sentPayloads(LiveEvent.strokeEnd), isEmpty);
      expect(hub.sentPayloads(LiveEvent.strokeBegin), isEmpty);
      challenge.seedStrokes('u2', [testStroke('s1')]);
      await goTo(tester, 100);
      // Only team rounds can be made longer.
      expect(find.text('\u200e+5 دقائق'), findsNothing);
      await reveal(tester);

      expect(find.text('حان وقت الكشف!'), findsOneWidget);
      expect(find.byType(DrawingCard), findsNWidgets(2));
      expect(find.text('رسمتك'), findsOneWidget);
      // Never to the own drawing.
      expect(find.text('امنح وساماً'), findsOneWidget);

      await tapText(tester, 'امنح وساماً');
      expect(find.text('وسام لـ ليلى'), findsOneWidget);
      await tapText(tester, 'أجمل ألوان');
      expect(challenge.round.drawingOf('u2')!.count(ChallengeBadge.colors), 1);
      expect(find.byType(BadgeChip), findsOneWidget);

      // Given once: it cannot be given again.
      await tapText(tester, 'امنح وساماً');
      expect(find.text('منحته لهذه الرسمة'), findsOneWidget);
      await tester.tap(find.text('أجمل ألوان'));
      await tester.pump();
      expect(server.calls.where((c) => c == 'badge'), hasLength(1));
    });

    testWidgets('each drawing opens and can be shared', (tester) async {
      await openRoom(tester);
      await start(tester);
      challenge.seedStrokes('u2', [testStroke('s1')]);
      await reveal(tester);

      await tap(tester, find.byType(PaperDrawing));
      expect(find.byType(DrawingViewer), findsOneWidget);
      expect(find.text('رسمة ليلى'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(
          find.descendant(
            of: find.byType(DrawingViewer),
            matching: find.byTooltip('مشاركة كصورة'),
          ),
        );
        for (var i = 0; i < 50 && scrapbook.shared.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();
      expect(scrapbook.shared.single.take(4), [0x89, 0x50, 0x4E, 0x47]);
    });

    testWidgets('someone who left is called a former member', (tester) async {
      await openRoom(tester);
      await start(tester);
      challenge.seedStrokes('u3', [testStroke('s1')]);
      boards.members[boardId]!.removeWhere((m) => m.userId == 'u3');
      challenge.memberLeft('u3');
      hub.receiveMessage(boardId, 'u3', const MemberRemovedMessage('u3'));
      await tester.pump(const Duration(seconds: 1));
      await reveal(tester);
      expect(find.text('عضو سابق'), findsOneWidget);
    });
  });

  group('after the reveal', () {
    testWidgets('an admin opens a new round with another mode', (tester) async {
      await openRoom(tester);
      await start(tester);
      await reveal(tester);
      expect(find.text('لم يرسم أحد شيئاً هذه المرة.'), findsOneWidget);
      await tapText(tester, 'جولة جديدة');
      await tapText(tester, 'مواجهة');
      await tapText(tester, 'افتح الجولة 2');
      expect(challenge.round.number, 2);
      expect(challenge.round.mode, ChallengeMode.versus);
      expect(find.byType(PickingView), findsOneWidget);
      expect(find.text('الجولة 2'), findsOneWidget);
    });

    testWidgets('members wait for an admin', (tester) async {
      setUpBoard(admin: false);
      await server.as('u2').fetchState(boardId);
      await openRoom(tester);
      for (final id in ['user-1', 'u2', 'u3']) {
        await server.as(id).setReady(challenge.round.id, ready: true);
      }
      await changed(tester);
      await reveal(tester);
      expect(find.text('جولة جديدة'), findsNothing);
      expect(find.text('يمكن للمشرف فتح الجولة التالية.'), findsOneWidget);
    });

    testWidgets('the menu shows all rounds so far', (tester) async {
      setUpBoard(options: _versus);
      await openRoom(tester);
      await start(tester);
      await drawLine(tester);
      await reveal(tester);
      await tap(tester, find.byTooltip('خيارات اللوحة'));
      await tapText(tester, 'كل الجولات');
      expect(find.text('الجولة 1'), findsOneWidget);
      expect(find.byType(DrawingCard), findsOneWidget);
    });

    testWidgets('a finished board shows every round, read-only', (
      tester,
    ) async {
      setUpBoard(options: _versus);
      final admin = server.as('user-1');
      await openRoom(tester);
      await start(tester);
      challenge.seedStrokes('u2', [testStroke('s1')]);
      await reveal(tester);
      await admin.giveBadge(
        challenge.round.id,
        drawingId: challenge.round.drawings.single.id,
        badge: ChallengeBadge.funny,
      );

      challenge.close();
      boards.finishBoard(boardId);
      hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
      await tester.pumpAndSettle();
      // The celebration of the finished board.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      expect(find.text('الجولة 1'), findsOneWidget);
      expect(find.byType(DrawingCard), findsOneWidget);
      expect(find.byType(BadgeChip), findsOneWidget);
      expect(find.text('امنح وساماً'), findsNothing);
      expect(find.text('جولة جديدة'), findsNothing);
    });
  });

  group('tips', () {
    testWidgets('a challenge has its own, once', (tester) async {
      // The tips of other rooms were seen already.
      final tips = MemoryRoomTipsStore()..seen.add('user-1');
      await openRoom(tester, tips: tips);
      for (final tip in [
        'شارك الكود لدعوة أصدقائك',
        'هذه هي الفكرة التي سترسمونها. تفوز الأكثر أصواتاً',
        'تريد فكرة أخرى؟ أضفها وصوّت لها',
        'اضغط هنا عندما تكون جاهزاً. يبدأ الوقت حين يجهز الجميع',
        'هنا تجد الجولات السابقة والتصويت لإنهاء اللوحة',
      ]) {
        expect(find.text(tip), findsOneWidget);
        await tester.tap(find.text(tip.startsWith('هنا') ? 'فهمت' : 'التالي'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(CoachMarks), findsNothing);
      expect(tips.seenChallenge, {'user-1'});
    });

    testWidgets('make way when the round starts', (tester) async {
      final tips = MemoryRoomTipsStore();
      await openRoom(tester, tips: tips);
      expect(find.byType(CoachMarks), findsOneWidget);
      await server.as('user-1').start(challenge.round.id);
      await changed(tester);
      expect(find.byType(CoachMarks), findsNothing);
      expect(find.byType(DrawingView), findsOneWidget);
      expect(tips.seenChallenge, isEmpty);
    });
  });

  for (final (name, size, scale) in [
    ('a small phone', const Size(360, 640), 1.0),
    ('large text', const Size(360, 720), 2.0),
  ]) {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      testWidgets('every step fits $name in ${locale.languageCode}', (
        tester,
      ) async {
        setUpBoard(options: _versus);
        await openRoom(tester, locale: locale);
        tester.view.physicalSize = size * 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpAndSettle();
        expect(
          (tester.takeException() as FlutterError?)?.toStringDeep(),
          isNull,
        );

        await server.as('user-1').start(challenge.round.id);
        await changed(tester);
        expect(
          (tester.takeException() as FlutterError?)?.toStringDeep(),
          isNull,
        );
        await drawLine(tester);
        challenge.seedStrokes('u2', [testStroke('s1')]);
        await reveal(tester);
        expect(
          (tester.takeException() as FlutterError?)?.toStringDeep(),
          isNull,
        );

        await server
            .as('user-1')
            .nextRound(
              boardId,
              afterNumber: 1,
              options: const ChallengeOptions(minutes: 5),
            );
        await server.as('user-1').start(challenge.round.id);
        await changed(tester);
        await goTo(tester, 60);
        await server.as('u2').voteExtension(challenge.round.id);
        await changed(tester);
        expect(find.byType(CountdownPill), findsOneWidget);
        expect(
          (tester.takeException() as FlutterError?)?.toStringDeep(),
          isNull,
        );
      });
    }
  }
}
