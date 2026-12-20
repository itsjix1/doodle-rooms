import 'dart:async';

import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/inbox_screen.dart';
import 'package:doodle_rooms/features/community/presentation/post_screen.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/publish_work_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_community.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

const _me = {'user-1': 'سارة'};
const _meAndLaila = {'user-1': 'سارة', 'u2': 'ليلى'};

void main() {
  late FakeCommunity community;
  late FakeCommunityServer server;

  setUp(() {
    community = FakeCommunity();
    server = community.server;
  });

  Future<ProviderContainer> openCommunity(
    WidgetTester tester, {
    bool guest = false,
    Locale? locale,
  }) async {
    final container = await pumpApp(
      tester,
      repository: guest ? FakeAuthRepository() : FakeAuthRepository.signedIn(),
      community: community,
      locale: locale,
    );
    await goTo(tester, container, AppRoutes.community);
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  final withdrawQuestion = find.text(
    'السحب نهائي، ولن يستطيع أحد نشر هذه اللوحة مرة أخرى. هل تريد السحب؟',
  );

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  /// Withdraws with the button, and says yes to the question.
  Future<void> withdraw(WidgetTester tester) async {
    await tapText(tester, 'اسحبها');
    expect(withdrawQuestion, findsOneWidget);
    await tap(tester, inDialog(find.text('اسحبها')));
    expect(withdrawQuestion, findsNothing);
  }

  Finder card(FakePost post) => find.byKey(ValueKey(post.id));
  Finder inCard(FakePost post, Finder finder) =>
      find.descendant(of: card(post), matching: finder);

  Future<void> openMenu(WidgetTester tester, FakePost post) =>
      tap(tester, inCard(post, find.byTooltip('خيارات أخرى')));

  group('feed', () {
    testWidgets('newest first, and the week by reactions', (tester) async {
      final old = server.addPost(age: const Duration(days: 3), named: {'u9'});
      final newer = server.addPost(age: const Duration(hours: 1));
      final ancient = server.addPost(age: const Duration(days: 9));
      old.reactions[PostReaction.love]!.addAll(['a', 'b']);
      old.reactions[PostReaction.cute]!.add('a');
      ancient.reactions[PostReaction.love]!.add('a');
      await openCommunity(tester);

      expect(find.byType(PostCard), findsNWidgets(3));
      expect(
        tester.getTopLeft(card(newer)).dx,
        greaterThan(tester.getTopLeft(card(old)).dx),
        reason: 'first in a right-to-left row',
      );
      expect(inCard(old, find.text('نورة')), findsOneWidget);
      expect(inCard(old, find.text('❤️🌸 3')), findsOneWidget);
      // Nobody is named without asking for it.
      expect(inCard(newer, find.text('فنان آخر')), findsOneWidget);

      await tapText(tester, 'الأكثر إعجاباً هذا الأسبوع');
      expect(card(old), findsOneWidget);
      expect(card(newer), findsNothing);
      expect(card(ancient), findsNothing);
    });

    testWidgets('loads pages of ten while scrolling', (tester) async {
      for (var i = 0; i < 25; i++) {
        server.addPost(age: Duration(hours: i));
      }
      await openCommunity(tester);
      final newest = server.pages.where((p) => p.list == PostList.newest);
      expect(newest.first, (list: PostList.newest, afterId: null, limit: 10));
      expect(newest.length, lessThan(3));

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('post-25')),
        600,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(newest.map((p) => p.afterId), [null, 'post-10', 'post-20']);
    });

    testWidgets('an error can be tried again', (tester) async {
      server.readFailure = BoardFailure.network;
      final post = server.addPost();
      await openCommunity(tester);
      expect(find.text('تعذّر تحميل الرسومات'), findsOneWidget);
      server.readFailure = null;
      await tapText(tester, 'حاول مرة أخرى');
      expect(card(post), findsOneWidget);
    });

    testWidgets('an empty community says how to start it', (tester) async {
      await openCommunity(tester, locale: AppLocales.english);
      expect(find.text('Nothing here yet'), findsOneWidget);
      await tapText(tester, 'Top this week');
      expect(find.text('No favourites this week yet'), findsOneWidget);
    });

    testWidgets('hiding a post is for this user, and can be undone', (
      tester,
    ) async {
      final post = server.addPost();
      await openCommunity(tester);
      await openMenu(tester, post);
      await tapText(tester, 'أخفِها عني');
      expect(card(post), findsNothing);
      expect(post.hiddenBy, {'user-1'});
      expect(post.status, PostStatus.published);

      await tapText(tester, 'تراجع');
      expect(card(post), findsOneWidget);
      expect(post.hiddenBy, isEmpty);
    });

    testWidgets('guests look around; the rest asks for an account', (
      tester,
    ) async {
      final post = server.addPost();
      await openCommunity(tester, guest: true);
      expect(find.text('منشوراتي'), findsNothing);

      await openMenu(tester, post);
      await tapText(tester, 'إبلاغ');
      expect(find.text('سجّل لتكمل'), findsOneWidget);
      await tapText(tester, 'ليس الآن');

      await tap(tester, inCard(post, find.byType(PostThumbnail)));
      expect(find.byType(PostScreen), findsOneWidget);
      await tapText(tester, 'أحببتها');
      expect(find.text('سجّل لتكمل'), findsOneWidget);
      expect(server.calls.toSet(), {'posts', 'strokes'});
    });

    testWidgets('signing out clears the pictures', (tester) async {
      server.addPost();
      final container = await openCommunity(tester);
      expect(community.cache.files, hasLength(1));
      await goTo(tester, container, AppRoutes.profile);
      await tapText(tester, 'تسجيل الخروج');
      expect(community.cache.files, isEmpty);
    });
  });

  group('reactions', () {
    testWidgets('each can be given once and taken back', (tester) async {
      final post = server.addPost();
      post.reactions[PostReaction.love]!.add('u2');
      await openCommunity(tester);
      await tap(tester, inCard(post, find.byType(PostThumbnail)));

      expect(find.text('❤️ 1'), findsOneWidget);
      await tapText(tester, 'أحببتها');
      await tapText(tester, 'مضحكة');
      expect(find.text('❤️ 2'), findsOneWidget);
      expect(find.text('😂 1'), findsOneWidget);
      expect(post.reactions[PostReaction.love], {'u2', 'user-1'});

      await tapText(tester, 'أحببتها');
      expect(find.text('❤️ 1'), findsOneWidget);
      expect(post.reactions[PostReaction.love], {'u2'});

      // The card knows.
      await tap(tester, find.byTooltip('إغلاق'));
      expect(inCard(post, find.text('❤️😂 2')), findsOneWidget);
    });

    testWidgets('show at once, and go when they are refused', (tester) async {
      final post = server.addPost();
      await openCommunity(tester);
      await tap(tester, inCard(post, find.byType(PostThumbnail)));
      final gate = server.reactionGate = Completer();
      await tester.tap(find.text('لطيفة'));
      await tester.pump();
      expect(find.text('🌸 1'), findsOneWidget);
      // A second tap waits for the first.
      await tester.tap(find.text('لطيفة'));
      await tester.pump();

      server.failures.add(const BoardFailureException(BoardFailure.network));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('🌸 0'), findsOneWidget);
      expect(server.calls.where((c) => c == 'react'), hasLength(1));
      expect(find.textContaining('لا يوجد اتصال'), findsOneWidget);
    });
  });

  group('reporting', () {
    testWidgets('needs a reason, then the post is gone', (tester) async {
      final post = server.addPost();
      await openCommunity(tester);
      await openMenu(tester, post);
      await tapText(tester, 'إبلاغ');

      final send = find.widgetWithText(FilledButton, 'أرسل البلاغ');
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      // Nothing to write.
      expect(find.byType(TextField), findsNothing);
      await tapText(tester, 'قواعد المجتمع');
      expect(
        community.opened.single.toString(),
        'https://itsjix1.github.io/doodle-rooms/community-rules.html',
      );

      await tapText(tester, 'يكشف معلومات شخصية');
      await tap(tester, send);
      expect(post.reports, {'user-1': ReportReason.personalInfo});
      expect(find.text('شكراً لك، سنراجعه.'), findsOneWidget);
      expect(card(post), findsNothing);
    });

    testWidgets('from the open post, which closes', (tester) async {
      final post = server.addPost();
      await openCommunity(tester);
      await tap(tester, inCard(post, find.byType(PostThumbnail)));
      await tap(
        tester,
        find.descendant(
          of: find.byType(PostScreen),
          matching: find.byTooltip('خيارات أخرى'),
        ),
      );
      await tapText(tester, 'إبلاغ');
      await tapText(tester, 'كراهية أو تنمّر');
      await tapText(tester, 'أرسل البلاغ');
      expect(find.byType(PostScreen), findsNothing);
      expect(post.reports, {'user-1': ReportReason.hateful});
    });

    testWidgets('a limit is explained in the sheet', (tester) async {
      final post = server.addPost();
      await openCommunity(tester);
      await openMenu(tester, post);
      await tapText(tester, 'إبلاغ');
      await tapText(tester, 'سبب آخر');
      server.failures.add(
        const BoardFailureException(
          BoardFailure.reportLimit,
          null,
          Duration(hours: 2, minutes: 10),
        ),
      );
      await tapText(tester, 'أرسل البلاغ');
      expect(
        find.text('يمكنك إرسال 20 بلاغاً في اليوم. حاول بعد 3 ساعات.'),
        findsOneWidget,
      );
      expect(post.reports, isEmpty);
    });

    testWidgets('not for the own posts', (tester) async {
      final post = server.addPost(artists: _me);
      await openCommunity(tester);
      expect(inCard(post, find.byTooltip('خيارات أخرى')), findsNothing);
      await tap(tester, inCard(post, find.byType(PostThumbnail)));
      expect(find.byTooltip('خيارات أخرى'), findsNothing);
      expect(find.text('اسحبها'), findsOneWidget);
    });

    testWidgets('the rules are shown as an address without a browser', (
      tester,
    ) async {
      community.canOpen = false;
      final post = server.addPost();
      await openCommunity(tester, locale: AppLocales.english);
      await tap(tester, inCard(post, find.byTooltip('More options')));
      await tapText(tester, 'Report');
      await tapText(tester, 'Community rules');
      expect(
        find.text(
          'https://itsjix1.github.io/doodle-rooms/en/community-rules.html',
        ),
        findsOneWidget,
      );
    });
  });

  group('publishing a finished board', () {
    late FakeBoardsRepository boards;
    late WorkRef work;

    Future<ProviderContainer> openBoard(
      WidgetTester tester, {
      BoardType type = BoardType.free,
      BoardStatus status = BoardStatus.finished,
    }) async {
      boards = FakeBoardsRepository();
      final id = boards
          .addBoard(
            type: type,
            status: status,
            boardMembers: [
              FakeBoardsRepository.me,
              FakeBoardsRepository.member('u2', 'ليلى'),
            ],
          )
          .id;
      work = WorkRef.board(id);
      if (type == BoardType.free) server.works[work] = _meAndLaila;
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        community: community,
        strokes: FakeStrokesRepository()..seed(id, [testStroke('s1')]),
      );
      unawaited(container.read(routerProvider).push(AppRoutes.boardPath(id)));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('anonymous unless the user wants their name shown', (
      tester,
    ) async {
      final container = await openBoard(tester);
      await tapText(tester, 'انشر في المجتمع');
      expect(find.byType(PublishSheet), findsOneWidget);
      expect(find.text('تظهر باسم «فنان آخر»'), findsOneWidget);
      expect(find.text('قواعد المجتمع'), findsOneWidget);
      await tapText(tester, 'انشر');

      expect(server.posts.single.named, isEmpty);
      expect(server.inbox.single.userId, 'u2');
      expect(find.text('منشورة في المجتمع'), findsOneWidget);
      expect(find.text('انشر في المجتمع'), findsNothing);

      await goTo(tester, container, AppRoutes.community);
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('فنانان آخران'), findsOneWidget);
    });

    testWidgets('with the own name, and only that one', (tester) async {
      await openBoard(tester);
      await tapText(tester, 'انشر في المجتمع');
      await tapText(tester, 'أظهر اسمي');
      expect(find.text('تظهر باسم «سارة»'), findsOneWidget);
      await tapText(tester, 'انشر');
      expect(server.posts.single.named, {'user-1'});
    });

    testWidgets('withdrawing it from the room is for good', (tester) async {
      await openBoard(tester);
      await tapText(tester, 'انشر في المجتمع');
      await tapText(tester, 'انشر');
      await tapText(tester, 'منشورة في المجتمع');
      await tapText(tester, 'أظهر اسمي');
      expect(server.posts.single.named, {'user-1'});
      await withdraw(tester);
      expect(server.posts.single.status, PostStatus.withdrawn);
      expect(find.text('مسحوبة من المجتمع'), findsOneWidget);
      expect(find.text('انشر في المجتمع'), findsNothing);
    });

    testWidgets('a refusal is explained in the sheet', (tester) async {
      await openBoard(tester);
      await tapText(tester, 'انشر في المجتمع');
      server.failures.add(
        const BoardFailureException(
          BoardFailure.publishLimit,
          null,
          Duration(minutes: 20),
        ),
      );
      await tapText(tester, 'انشر');
      expect(
        find.text('يمكنك نشر 6 أعمال في اليوم. حاول بعد ساعة.'),
        findsOneWidget,
      );
      expect(server.posts, isEmpty);
    });

    testWidgets('someone who joined later sees it, without the controls', (
      tester,
    ) async {
      await openBoard(tester);
      server.works.clear();
      server.addPost(artists: {'u2': 'ليلى'}, work: work);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PublishWorkButton)),
      );
      await goTo(tester, container, AppRoutes.home);
      unawaited(
        container.read(routerProvider).push(AppRoutes.boardPath(work.boardId)),
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'منشورة في المجتمع');
      expect(find.text('اسحبها'), findsNothing);
    });

    testWidgets('never a scrapbook', (tester) async {
      await openBoard(tester, type: BoardType.scrapbook);
      expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
      expect(find.byType(PublishWorkButton), findsNothing);
    });

    testWidgets('not a board that is still open', (tester) async {
      await openBoard(tester, status: BoardStatus.active);
      expect(find.byType(PublishWorkButton), findsNothing);
    });
  });

  group('publishing from a round', () {
    Future<ChallengeRound> reveal(
      WidgetTester tester,
      ChallengeMode mode,
    ) async {
      final boards = FakeBoardsRepository();
      final challenges = FakeChallengeServer();
      final boardId = boards
          .addBoard(
            type: BoardType.challenge,
            boardMembers: [
              FakeBoardsRepository.me,
              FakeBoardsRepository.member('u2', 'ليلى'),
            ],
          )
          .id;
      final challenge = challenges.addBoard(
        boardId,
        members: () => {for (final m in boards.members[boardId]!) m.userId},
        admins: () => {'user-1'},
        options: ChallengeOptions(mode: mode, minutes: 5),
        isPrivate: true,
      );
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        challenge: challenges,
        community: community,
      );
      unawaited(
        container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'ابدأ الآن');
      challenge
        ..seedStrokes('user-1', [testStroke('s1')])
        ..seedStrokes('u2', [testStroke('s2')]);
      await tester.pump(
        challenge.round.endsAt!.difference(challenges.now) +
            const Duration(seconds: 5),
      );
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpAndSettle();
      final round = challenge.round;
      server.works[WorkRef.round(boardId, round.id)] = _meAndLaila;
      if (round.drawingOf('user-1') case final mine?) {
        server.works[WorkRef.round(boardId, round.id, drawingId: mine.id)] =
            _me;
      }
      return round;
    }

    testWidgets('the team drawing, by any member', (tester) async {
      final round = await reveal(tester, ChallengeMode.team);
      expect(find.byType(PublishWorkButton), findsOneWidget);
      await tapText(tester, 'انشر في المجتمع');
      expect(find.textContaining('سيصل إشعار'), findsOneWidget);
      await tapText(tester, 'انشر');
      final post = server.posts.single;
      expect(post.kind, PostKind.team);
      expect(post.work!.roundId, round.id);
      expect(post.work!.drawingId, isNull);
      expect(find.text('منشورة في المجتمع'), findsOneWidget);
    });

    testWidgets('in versus only the own drawing', (tester) async {
      final round = await reveal(tester, ChallengeMode.versus);
      // Two drawings, one button.
      expect(find.byType(PublishWorkButton), findsOneWidget);
      await tapText(tester, 'انشر في المجتمع');
      expect(find.textContaining('سيصل إشعار'), findsNothing);
      await tapText(tester, 'انشر');
      final post = server.posts.single;
      expect(post.kind, PostKind.versus);
      expect(post.work!.drawingId, round.drawingOf('user-1')!.id);
      expect(server.inbox, isEmpty);
    });
  });

  group('inbox', () {
    FakePost publishedByLaila() {
      final post = server.addPost(artists: _meAndLaila, publisherId: 'u2');
      server.sendNotices(post);
      return post;
    }

    Future<ProviderContainer> openHome(WidgetTester tester) => pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      community: community,
    );

    testWidgets('the bell counts what is new, until it was read', (
      tester,
    ) async {
      publishedByLaila();
      publishedByLaila();
      final semantics = tester.ensureSemantics();
      await openHome(tester);
      expect(
        find.bySemanticsLabel('الإشعارات، إشعاران جديدان'),
        findsOneWidget,
      );
      expect(find.text('2'), findsOneWidget);

      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      expect(find.text('نُشرت لوحتكم في المجتمع'), findsNWidgets(2));
      // Still marked while the list is open.
      expect(find.text('جديد'), findsNWidgets(2));
      expect(server.inbox.every((n) => n.seen), isTrue);

      await tap(tester, find.byType(BackButton));
      expect(find.bySemanticsLabel('الإشعارات'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('shows the own name on one tap', (tester) async {
      final post = publishedByLaila();
      await openHome(tester);
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      expect(find.text('تظهر باسم «فنان آخر»'), findsOneWidget);
      await tapText(tester, 'أظهر اسمي');
      expect(post.named, {'user-1'});
      expect(find.text('تظهر باسم «سارة»'), findsOneWidget);
      await tapText(tester, 'أظهر اسمي');
      expect(post.named, isEmpty);
    });

    testWidgets('withdrawing asks first, and Cancel is the default', (
      tester,
    ) async {
      final post = publishedByLaila();
      await openHome(tester);
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));

      await tapText(tester, 'اسحبها');
      expect(withdrawQuestion, findsOneWidget);
      await tap(tester, inDialog(find.text('إلغاء')));
      expect(withdrawQuestion, findsNothing);
      expect(post.status, PostStatus.published);

      // Enter takes the default.
      await tapText(tester, 'اسحبها');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(withdrawQuestion, findsNothing);
      expect(post.status, PostStatus.published);

      // So does a tap outside.
      await tapText(tester, 'اسحبها');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(withdrawQuestion, findsNothing);
      expect(post.status, PostStatus.published);
      expect(server.calls, isNot(contains('withdraw')));
      expect(find.text('اسحبها'), findsOneWidget);
    });

    testWidgets('withdraws after the question', (tester) async {
      final post = publishedByLaila();
      final container = await openHome(tester);
      await goTo(tester, container, AppRoutes.community);
      expect(card(post), findsOneWidget);
      await goTo(tester, container, AppRoutes.home);
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      await withdraw(tester);
      expect(post.status, PostStatus.withdrawn);
      expect(find.text('مسحوبة من المجتمع'), findsOneWidget);
      expect(find.text('أظهر اسمي'), findsNothing);

      await goTo(tester, container, AppRoutes.community);
      expect(card(post), findsNothing);
      expect(community.cache.files, isEmpty);
    });

    testWidgets('a refusal stays next to the buttons', (tester) async {
      publishedByLaila();
      await openHome(tester);
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      server.failures.add(const BoardFailureException(BoardFailure.network));
      await withdraw(tester);
      expect(
        find.descendant(
          of: find.byType(NoticeCard),
          matching: find.textContaining('لا يوجد اتصال'),
        ),
        findsOneWidget,
      );
      expect(find.text('اسحبها'), findsOneWidget);
    });

    testWidgets('guests are asked for an account', (tester) async {
      final auth = FakeAuthRepository();
      final container = await pumpApp(
        tester,
        repository: auth,
        community: community,
      );
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      expect(find.text('سجّل لتكمل'), findsOneWidget);
      expect(container.read(isSignedInProvider), isFalse);
      expect(server.calls, isEmpty);
    });

    testWidgets('without notices says what they are for', (tester) async {
      await openHome(tester);
      await tap(tester, find.byIcon(Icons.notifications_none_rounded));
      expect(find.text('لا إشعارات بعد'), findsOneWidget);
    });
  });

  testWidgets('my posts also show what is under review', (tester) async {
    final hidden = server.addPost(artists: _meAndLaila)
      ..status = PostStatus.hidden;
    final removed = server.addPost(artists: _me)..status = PostStatus.removed;
    final withdrawn = server.addPost(artists: _me)
      ..status = PostStatus.withdrawn;
    server.addPost();
    await openCommunity(tester);
    expect(card(hidden), findsNothing);

    await tapText(tester, 'منشوراتي');
    expect(inCard(hidden, find.text('مخفية حتى تُراجَع')), findsOneWidget);
    expect(inCard(removed, find.text('أزالها الإشراف')), findsOneWidget);
    expect(card(withdrawn), findsNothing);

    await tap(tester, inCard(hidden, find.byType(PostThumbnail)));
    // No reactions while nobody else can see it, but it can be withdrawn.
    expect(find.text('أحببتها'), findsNothing);
    await withdraw(tester);
    expect(hidden.status, PostStatus.withdrawn);
    expect(find.text('لم تعد هذه الرسمة في المجتمع'), findsOneWidget);
  });

  testWidgets('a large font fits on the cards and the open post', (
    tester,
  ) async {
    final post = server.addPost(
      artists: {..._meAndLaila, 'u3': 'عبد الرحمن المتوكل على الله'},
      named: {'u3', 'u2'},
      idea: const PostIdea(
        mood: PromptMood.cozy,
        textAr: 'قطة تدير مقهى في الغابة',
        textEn: 'A cat running a café in the woods',
      ),
    );
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openCommunity(tester);
    await tapText(tester, 'منشوراتي');
    await tap(tester, inCard(post, find.byType(PostThumbnail)).last);
    expect(find.text('قطة تدير مقهى في الغابة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
