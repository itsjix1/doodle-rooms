import 'dart:async';
import 'dart:convert';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/boards/application/boards_providers.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_deletion.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/board_deletion_widgets.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// Taking a finished board off the own list, and deleting a board together.
void main() {
  const title = 'قطط في الفضاء';
  const deletedMessage = 'حُذفت لوحة «$title» للجميع.';
  const ask = 'حذف للجميع';
  const yes = 'نعم، احذفها';
  const no = 'لا، أبقِها';

  late FakeBoardsRepository boards;
  late FakeRealtimeHub hub;
  late FakeVoice voice;
  late MemoryDraftStore drafts;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 90);
  final omar = FakeBoardsRepository.member('u3', 'عمر', minutesAgo: 3);

  setUp(() {
    boards = FakeBoardsRepository();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
    drafts = MemoryDraftStore();
    boardId = boards
        .addBoard(
          title: title,
          boardMembers: [FakeBoardsRepository.me, laila, omar],
        )
        .id;
  });

  Future<ProviderContainer> pump(WidgetTester tester, {Locale? locale}) =>
      pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        realtime: hub,
        voice: voice,
        drafts: drafts,
        locale: locale,
      );

  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    Locale? locale,
  }) async {
    final container = await pump(tester, locale: locale);
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> chooseDelete(WidgetTester tester) async {
    await tap(tester, find.byTooltip('خيارات اللوحة'));
    await tap(tester, find.text(ask));
  }

  /// Another member changed something about the vote, and said so.
  Future<void> announced(WidgetTester tester) async {
    hub.receiveMessage(boardId, 'u2', const VoteChangedMessage());
    await tester.pumpAndSettle();
  }

  Finder inDialog(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

  final banner = find.byType(BoardDeletionBanner);

  int hints() => hub
      .sentPayloads(const VoteChangedMessage().event, userId: 'user-1')
      .length;

  void expectHome(ProviderContainer container) {
    expect(currentLocation(container), AppRoutes.home);
    expect(find.byType(DrawingCanvas), findsNothing);
    expect(find.text(deletedMessage), findsOneWidget);
    expect(find.text(title), findsNothing, reason: 'not in "my boards"');
  }

  group('asking', () {
    testWidgets('explains it first, then tells the others', (tester) async {
      await openRoom(tester);
      expect(banner, findsNothing);
      await chooseDelete(tester);
      expect(
        inDialog(
          'لن تُحذف إلا إذا وافق جميع أعضائها خلال 7 أيام. وعندها تُحذف '
          'رسوماتها وصورها وما نُشر منها في المجتمع نهائيًا.',
        ),
        findsOneWidget,
      );
      expect(boards.deletionCalls, isEmpty);
      final before = hints();
      await tap(tester, inDialog('إرسال الطلب'));

      expect(boards.deletionCalls, [(boardId: boardId, alone: false)]);
      expect(hints(), before + 1);
      expect(banner, findsOneWidget);
      expect(find.text('طلبتَ حذف هذه اللوحة للجميع'), findsOneWidget);
      expect(find.text('إلغاء الطلب'), findsOneWidget);
      expect(find.text(yes), findsNothing, reason: 'said with asking');
      expect(find.byType(DrawingCanvas), findsOneWidget);
    });

    testWidgets('can be called off in the dialog', (tester) async {
      await openRoom(tester);
      await chooseDelete(tester);
      await tap(tester, inDialog('إلغاء'));
      expect(boards.deletionCalls, isEmpty);
      expect(banner, findsNothing);
    });

    testWidgets('says how long to wait after a refused one', (tester) async {
      boards.deletionFailure = const BoardFailureException(
        BoardFailure.deletionCooldown,
        null,
        Duration(hours: 3),
      );
      await openRoom(tester);
      await chooseDelete(tester);
      await tap(tester, inDialog('إرسال الطلب'));
      expect(
        find.text('طلبتَ ذلك قبل وقت قصير. يمكنك الطلب مجددًا بعد 3 ساعات.'),
        findsOneWidget,
      );
      expect(banner, findsNothing);
    });

    testWidgets('someone alone deletes the board at once', (tester) async {
      boards.members[boardId] = [FakeBoardsRepository.me];
      final container = await openRoom(tester);
      await chooseDelete(tester);
      expect(find.textContaining('أنت عضوها الوحيد'), findsOneWidget);
      await tap(tester, inDialog('حذف'));
      expect(boards.deletionCalls, [(boardId: boardId, alone: true)]);
      expectHome(container);
      expect(hub.channelOf('user-1').closed, isTrue);
    });

    testWidgets('asks again when the others left in the meantime', (
      tester,
    ) async {
      final container = await openRoom(tester);
      await chooseDelete(tester);
      boards.members[boardId] = [FakeBoardsRepository.me];
      await tap(tester, inDialog('إرسال الطلب'));
      expect(boards.deletedBoards, isEmpty);
      expect(find.textContaining('أنت عضوها الوحيد'), findsOneWidget);
      await tap(tester, inDialog('حذف'));
      expectHome(container);
    });

    testWidgets('is not possible while a request is open', (tester) async {
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      await tap(tester, find.byTooltip('خيارات اللوحة'));
      await tester.tap(find.text(ask), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(boards.deletionCalls, isEmpty);
    });
  });

  group('the banner', () {
    testWidgets('shows who asked and who agreed, by name and avatar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);

      expect(find.text('طلب ليلى حذف هذه اللوحة للجميع'), findsOneWidget);
      expect(find.text('وافق 1 من 3 · بقيت 7 أيام'), findsOneWidget);
      expect(
        find.descendant(of: banner, matching: find.byType(AvatarView)),
        findsNWidgets(3),
      );
      for (final name in ['سارة', 'ليلى', 'عمر']) {
        expect(
          find.descendant(of: banner, matching: find.text(name)),
          findsOneWidget,
        );
      }
      expect(find.bySemanticsLabel('ليلى: موافق'), findsOneWidget);
      expect(find.bySemanticsLabel('عمر: لم يُجب بعد'), findsOneWidget);
      expect(find.text(yes), findsOneWidget);
      expect(find.text(no), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('appears, changes and goes with what the others do', (
      tester,
    ) async {
      await openRoom(tester);
      boards.askDeletion(boardId, 'u2');
      await announced(tester);
      expect(find.text('وافق 1 من 3 · بقيت 7 أيام'), findsOneWidget);

      boards.answerDeletion(boardId, 'u3', agree: true);
      await announced(tester);
      expect(find.text('وافق 2 من 3 · بقيت 7 أيام'), findsOneWidget);

      boards.answerDeletion(boardId, 'u3', agree: false);
      await announced(tester);
      expect(banner, findsNothing);
    });

    testWidgets('also when nobody says so', (tester) async {
      await openRoom(tester);
      boards.askDeletion(boardId, 'u2');
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);
    });

    testWidgets('goes when someone joins, who cancels the request', (
      tester,
    ) async {
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      boards.deletions.remove(boardId);
      boards.members[boardId]!.add(
        FakeBoardsRepository.member('u4', 'نورة', minutesAgo: 0),
      );
      hub.setRemotePresence(boardId, [
        {'user_id': 'u4', 'at': 1},
      ]);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });

    testWidgets('folds to one line and back', (tester) async {
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      final open = tester.getSize(banner).height;
      await tap(tester, find.byTooltip('عرض أقل'));
      expect(find.text(yes), findsNothing);
      expect(tester.getSize(banner).height, lessThan(open / 2));
      await tap(tester, find.byTooltip('عرض الأصوات'));
      expect(find.text(yes), findsOneWidget);
    });

    testWidgets('fits a small screen with large text, in English', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(960, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: Column(
                children: [
                  BoardDeletionBanner(
                    request: boards.askDeletion(
                      boardId,
                      'u2',
                      left: const Duration(hours: 5),
                    ),
                    members: [
                      FakeBoardsRepository.me,
                      for (var i = 2; i <= 4; i++)
                        FakeBoardsRepository.member(
                          'u$i',
                          'A rather long display name $i',
                        ),
                    ],
                    userId: 'user-1',
                    busy: false,
                    onVote: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 of 4 agreed · last day'), findsOneWidget);
      expect(find.text('Yes, delete'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is there in a challenge too', (tester) async {
      final server = FakeChallengeServer();
      boardId = boards
          .addBoard(
            type: BoardType.challenge,
            title: title,
            boardMembers: [FakeBoardsRepository.me, laila],
          )
          .id;
      server.addBoard(
        boardId,
        members: () => {for (final m in boards.members[boardId]!) m.userId},
        admins: () => {'user-1'},
        options: const ChallengeOptions(minutes: 5),
        isPrivate: true,
      );
      boards.askDeletion(boardId, 'u2');
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        challenge: server,
        realtime: hub,
      );
      unawaited(
        container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
      );
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tap(tester, find.text(yes));
      await tap(tester, inDialog(yes));
      expect(currentLocation(container), AppRoutes.home);
      expect(find.text(deletedMessage), findsOneWidget);
    });
  });

  group('answering', () {
    testWidgets('a yes is confirmed first, and shown', (tester) async {
      final request = boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      await tap(tester, find.text(yes));
      expect(find.textContaining('عندما يوافق جميع الأعضاء'), findsOneWidget);
      await tap(tester, inDialog('إلغاء'));
      expect(boards.deletionVoteCalls, isEmpty);

      final before = hints();
      await tap(tester, find.text(yes));
      await tap(tester, inDialog(yes));
      expect(boards.deletionVoteCalls, [(requestId: request.id, agree: true)]);
      expect(hints(), before + 1);
      expect(find.text('وافق 2 من 3 · بقيت 7 أيام'), findsOneWidget);
      expect(find.text(yes), findsNothing);
      expect(find.text('إلغاء الطلب'), findsOneWidget);
    });

    testWidgets('the last yes deletes the board and goes home', (tester) async {
      boards
        ..askDeletion(boardId, 'u2')
        ..answerDeletion(boardId, 'u3', agree: true);
      final container = await openRoom(tester);
      final before = hints();
      await tap(tester, find.text(yes));
      expect(find.textContaining('ستُحذف فورًا'), findsOneWidget);
      await tap(tester, inDialog(yes));
      expect(boards.deletedBoards, {boardId});
      expect(hints(), before + 1, reason: 'the others are inside too');
      expectHome(container);
      expect(hub.channelOf('user-1').closed, isTrue);
    });

    testWidgets('a no cancels it for everyone', (tester) async {
      final request = boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      final before = hints();
      await tap(tester, find.text(no));
      expect(boards.deletionVoteCalls, [(requestId: request.id, agree: false)]);
      expect(hints(), before + 1);
      expect(banner, findsNothing);
      expect(find.text('أُلغي الطلب، وستبقى اللوحة.'), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsOneWidget);
    });

    testWidgets('too late: says that the request is over', (tester) async {
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      boards.deletions.remove(boardId);
      await tap(tester, find.text(no));
      expect(find.text('أُلغي الطلب أو انتهت مدته.'), findsOneWidget);
      expect(banner, findsNothing);
    });
  });

  group('a board that is deleted while someone is inside', () {
    testWidgets('sends them home with a clear message', (tester) async {
      drafts.drafts.clear();
      final container = await openRoom(tester);
      await tap(tester, find.text('انضم إلى الصوت'));
      expect(voice.rooms.last.connected, isTrue);
      await tester.dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)),
        const Offset(80, 40),
      );
      await tester.pump(const Duration(seconds: 2));

      boards.eraseBoard(boardId);
      await announced(tester);
      expectHome(container);
      expect(hub.channelOf('user-1').closed, isTrue);
      expect(voice.rooms.last.disposed, isTrue);
      expect(drafts.drafts, isEmpty, reason: 'nothing to come back to');
    });

    testWidgets('in English too, also from an open dialog', (tester) async {
      final container = await openRoom(tester, locale: const Locale('en'));
      await tap(tester, find.byTooltip('Board options'));
      await tap(tester, find.text('Delete for everyone'));
      expect(find.byType(AlertDialog), findsOneWidget);
      boards.eraseBoard(boardId);
      await announced(tester);
      expect(currentLocation(container), AppRoutes.home);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('The board “$title” was deleted for everyone.'),
        findsOneWidget,
      );
    });

    testWidgets('is noticed in a finished board, which has no channel', (
      tester,
    ) async {
      boards.finishBoard(boardId);
      final container = await openRoom(tester);
      expect(hub.channels, isEmpty);
      boards.eraseBoard(boardId);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expectHome(container);
    });

    testWidgets('being removed is still something else', (tester) async {
      await openRoom(tester);
      boards.members[boardId]!.removeWhere((m) => m.userId == 'user-1');
      hub.receiveMessage(boardId, 'u2', const MemberRemovedMessage('user-1'));
      await tester.pumpAndSettle();
      expect(find.text('لم تعد عضوًا في لوحة «$title».'), findsOneWidget);
      expect(find.text(deletedMessage), findsNothing);
    });

    testWidgets('opening it later says so as well', (tester) async {
      boards.eraseBoard(boardId);
      final container = await openRoom(tester);
      expect(find.text('حُذفت هذه اللوحة'), findsOneWidget);
      expect(find.text('وافق جميع أعضائها على حذفها.'), findsOneWidget);
      await tap(tester, find.text('العودة إلى الرئيسية'));
      expect(currentLocation(container), AppRoutes.home);
    });
  });

  group('leaving completes the vote', () {
    setUp(() {
      boards
        ..askDeletion(boardId, 'u2')
        ..answerDeletion(boardId, 'u3', agree: true);
    });

    testWidgets('and the confirmation says so', (tester) async {
      final container = await openRoom(tester);
      await tap(tester, find.byTooltip('خيارات اللوحة'));
      await tap(tester, find.text('مغادرة اللوحة'));
      expect(
        find.textContaining('إذا غادرت الآن فستُحذف للجميع'),
        findsOneWidget,
      );
      await tap(tester, inDialog('مغادرة'));
      expect(boards.deletedBoards, {boardId});
      expect(currentLocation(container), AppRoutes.home);
    });

    testWidgets('the same for removing the last one', (tester) async {
      // Omar did not answer, this user did.
      boards.deletions.clear();
      boards
        ..askDeletion(boardId, 'user-1')
        ..answerDeletion(boardId, 'u2', agree: true);
      final container = await openRoom(tester);
      await tap(tester, find.byTooltip('خيارات اللوحة'));
      await tap(tester, find.text('إدارة الأعضاء'));
      await tap(tester, find.byTooltip('خيارات عمر'));
      await tap(tester, find.text('إزالة من اللوحة'));
      expect(
        find.textContaining('إذا أزلت عمر الآن فستُحذف للجميع'),
        findsOneWidget,
      );
      await tap(tester, inDialog('إزالة'));
      expectHome(container);
    });

    testWidgets('not while someone else has not answered', (tester) async {
      boards.deletions.clear();
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      await tap(tester, find.byTooltip('خيارات اللوحة'));
      await tap(tester, find.text('مغادرة اللوحة'));
      expect(
        find.text('يمكنك العودة بالكود ما دامت اللوحة نشطة.'),
        findsOneWidget,
      );
    });
  });

  group('the list of active boards', () {
    testWidgets('has a badge while a request is open', (tester) async {
      await pump(tester);
      expect(find.byType(BoardDeletionBadge), findsNothing);
      boards.askDeletion(boardId, 'u2');
      // Back from another app.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('صوّت على الحذف'), findsOneWidget);
    });

    testWidgets('and says when this user has answered', (tester) async {
      boards.askDeletion(boardId, 'user-1');
      await pump(tester);
      expect(find.text('طلب حذف معلّق'), findsOneWidget);
    });

    testWidgets('follows the vote in the room', (tester) async {
      boards.askDeletion(boardId, 'u2');
      final container = await openRoom(tester);
      await tap(tester, find.text(yes));
      await tap(tester, inDialog(yes));
      await goTo(tester, container, AppRoutes.home);
      expect(find.text('طلب حذف معلّق'), findsOneWidget);
    });
  });

  group('the list of finished boards', () {
    late ProviderContainer container;
    const options = 'خيارات $title';

    Future<void> openProfile(WidgetTester tester) async {
      container = await pump(tester);
      await goTo(tester, container, AppRoutes.profile);
    }

    setUp(() => boards.finishBoard(boardId));

    testWidgets('a board can be taken off it, and put back', (tester) async {
      final now = DateTime.now();
      for (final (id, days) in [('newer', -1), ('older', 1)]) {
        boards.addBoard(
          id: id,
          title: id,
          status: BoardStatus.finished,
          finishedAt: now.subtract(Duration(days: days)),
        );
      }
      await openProfile(tester);
      await tap(tester, find.byTooltip(options));
      await tap(tester, find.text('إزالة من قائمتي'));

      expect(boards.hiddenBoards, {boardId});
      expect(find.text(title), findsNothing);
      expect(find.text('أُزيلت من قائمتك فقط.'), findsOneWidget);

      await tap(tester, find.text('تراجع'));
      expect(boards.hiddenBoards, isEmpty);
      // Where it was.
      final [newer, back, older] = [
        for (final text in ['newer', title, 'older'])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(newer < back && back < older, isTrue);
    });

    testWidgets('the last one too: undo works on an empty list', (
      tester,
    ) async {
      await openProfile(tester);
      await tap(tester, find.byTooltip(options));
      await tap(tester, find.text('إزالة من قائمتي'));
      expect(
        find.text('ستظهر هنا اللوحات التي تُكملها مع أصدقائك.'),
        findsOneWidget,
      );
      await tap(tester, find.text('تراجع'));
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('it stays when that fails', (tester) async {
      boards.hideFailure = BoardFailure.network;
      await openProfile(tester);
      await tap(tester, find.byTooltip(options));
      await tap(tester, find.text('إزالة من قائمتي'));
      expect(find.text(title), findsOneWidget);
      expect(find.text('تراجع'), findsNothing);
    });

    testWidgets('hiding all that was loaded shows older ones', (tester) async {
      final now = DateTime.now();
      for (var i = 0; i < 20; i++) {
        boards.addBoard(
          id: 'old-$i',
          title: 'old $i',
          status: BoardStatus.finished,
          finishedAt: now.subtract(Duration(days: i + 1)),
        );
      }
      await openProfile(tester);
      final notifier = container.read(finishedBoardsProvider.notifier);
      final loaded = container.read(finishedBoardsProvider).value!.boards;
      expect(loaded, hasLength(20));
      for (final board in loaded) {
        await notifier.hide(board);
      }
      await tester.pumpAndSettle();
      expect(find.text('old 19'), findsOneWidget);
    });

    testWidgets('undo after a reload leaves no gap in the pages', (
      tester,
    ) async {
      final now = DateTime.now();
      for (var i = 0; i < 24; i++) {
        boards.addBoard(
          id: 'old-$i',
          title: 'old $i',
          status: BoardStatus.finished,
          finishedAt: now.subtract(Duration(days: i + 1)),
        );
      }
      await openProfile(tester);
      final provider = finishedBoardsProvider;
      await container.read(provider.notifier).loadMore();
      final oldest = container.read(provider).value!.boards.last;
      expect(oldest.board.id, 'old-23');
      await container.read(provider.notifier).hide(oldest);
      container.invalidate(provider);
      await container.read(provider.future);

      await container.read(provider.notifier).unhide(oldest);
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();
      expect(container.read(provider).value!.boards.map((b) => b.board.id), [
        boardId,
        for (var i = 0; i < 24; i++) 'old-$i',
      ]);
      await tester.pumpAndSettle();
    });

    testWidgets('asks for a deletion from there, and shows the badge', (
      tester,
    ) async {
      await openProfile(tester);
      await tap(tester, find.byTooltip(options));
      await tap(tester, find.text(ask));
      await tap(tester, inDialog('إرسال الطلب'));
      expect(boards.deletionCalls, [(boardId: boardId, alone: false)]);
      expect(find.text('طلب حذف معلّق'), findsOneWidget);
      expect(
        find.text('أُرسل الطلب. تُحذف اللوحة عندما يوافق الجميع.'),
        findsOneWidget,
      );
    });

    testWidgets('someone alone deletes it from there', (tester) async {
      boards.members[boardId] = [FakeBoardsRepository.me];
      await openProfile(tester);
      await tap(tester, find.byTooltip(options));
      await tap(tester, find.text(ask));
      await tap(tester, inDialog('حذف'));
      expect(boards.deletedBoards, {boardId});
      expect(find.text(deletedMessage), findsOneWidget);
      expect(find.text(title), findsNothing);
    });

    testWidgets('pulling it down shows what the others asked', (tester) async {
      await openProfile(tester);
      boards.askDeletion(boardId, 'u2');
      await tester.fling(find.text(title), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('صوّت على الحذف'), findsOneWidget);
    });

    testWidgets('the vote works in a finished board', (tester) async {
      boards.askDeletion(boardId, 'u2');
      await openRoom(tester);
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      await tap(tester, find.text(yes));
      await tap(tester, inDialog(yes));
      expect(find.text('وافق 2 من 3 · بقيت 7 أيام'), findsOneWidget);
    });
  });

  test('who is left to agree', () {
    BoardDeletionRequest request(Set<String> votes) => BoardDeletionRequest(
      id: 'r',
      startedBy: 'u2',
      expiresAt: DateTime(2027),
      votes: votes,
    );
    final members = [FakeBoardsRepository.me, laila, omar];
    expect(request({'u2', 'u3'}).waitsOnlyFor('user-1', members), isTrue);
    expect(request({'u2'}).waitsOnlyFor('user-1', members), isFalse);
    expect(request({'u2'}).waitsOnlyFor('u2', members), isFalse);
    // Nobody would be left: the board expires instead.
    expect(
      request({'user-1'}).waitsOnlyFor('user-1', [FakeBoardsRepository.me]),
      isFalse,
    );
  });

  group('SupabaseBoardsRepository', () {
    late List<(String, Map<String, dynamic>)> calls;
    late Map<String, Object?> answers;
    late SupabaseBoardsRepository repository;

    setUp(() {
      calls = [];
      answers = {};
      final client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final name = request.url.pathSegments.last;
          calls.add((
            name,
            request.body.isEmpty
                ? const {}
                : jsonDecode(request.body) as Map<String, dynamic>? ?? const {},
          ));
          final answer = answers[name];
          final failed = answer is String && answer.startsWith('error:');
          return http.Response(
            jsonEncode(
              failed
                  ? {'code': 'P0001', 'message': answer.substring(6)}
                  : answer,
            ),
            failed ? 400 : 200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      repository = SupabaseBoardsRepository(client);
    });

    // As the functions in *_board_deletion.sql answer.
    const open = {
      'deleted': false,
      'request': {
        'id': 'r1',
        'started_by': 'u2',
        'created_at': '2026-12-22T10:00:00+00:00',
        'expires_at': '2026-12-29T10:00:00+00:00',
        'votes': ['u2', 'u3'],
      },
    };
    const gone = {'deleted': true, 'request': null};

    test('asks, votes and reads', () async {
      answers = {
        'request_board_deletion': open,
        'vote_board_deletion': gone,
        'get_board_deletion': {'deleted': false, 'request': null},
      };
      final asked = await repository.requestDeletion('b1');
      expect(asked.deleted, isFalse);
      expect(asked.request!.votes, {'u2', 'u3'});
      expect(asked.request!.expiresAt, DateTime.utc(2026, 12, 29, 10));
      final voted = await repository.voteDeletion('r1', agree: true);
      expect(voted.deleted, isTrue);
      expect(await repository.fetchDeletion('b1'), isNull);
      expect(calls.map((c) => c.$1), [
        'request_board_deletion',
        'vote_board_deletion',
        'get_board_deletion',
      ]);
      expect(calls[0].$2, {'p_board_id': 'b1', 'p_alone': false});
      expect(calls[1].$2, {'p_request_id': 'r1', 'p_agree': true});
      expect(calls[2].$2, {'p_board_id': 'b1'});
    });

    Future<BoardFailure> openFailure() async {
      try {
        await repository.fetchRoom('b1');
      } on BoardFailureException catch (error) {
        return error.failure;
      }
      return fail('The room opened');
    }

    test('tells a deleted board from one that was never there', () async {
      answers = {
        'boards': const <Object>[],
        'get_board_members': 'error:not_a_member',
        'board_deleted_at': '2026-12-22T10:00:00+00:00',
      };
      expect(await openFailure(), BoardFailure.boardDeleted);
      answers['board_deleted_at'] = null;
      expect(await openFailure(), BoardFailure.boardNotFound);
      answers['board_deleted_at'] = 'error:profile_required';
      expect(await openFailure(), BoardFailure.boardNotFound);
    });

    test('reads the badges of a list, also from an older server', () async {
      final row = {
        'id': 'b1',
        'code': 'ABCDEFGH',
        'type': 'free',
        'title': 'x',
        'max_players': 4,
        'visibility': 'private',
        'status': 'active',
        'owner_id': 'u1',
        'role': 'admin',
        'member_count': 2,
        'last_activity_at': '2026-12-22T10:00:00+00:00',
        'created_at': '2026-12-22T10:00:00+00:00',
      };
      answers['my_boards'] = [
        {...row, 'deletion_pending': true, 'deletion_voted': true},
        row,
      ];
      final [pending, plain] = await repository.myBoards();
      expect((pending.deletionPending, pending.deletionVoted), (true, true));
      expect((plain.deletionPending, plain.deletionVoted), (false, false));
    });
  });
}
