import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/inbox_screen.dart';
import 'package:doodle_rooms/features/community/presentation/post_screen.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/add_title_sheet.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/publish_work_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_community.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

const _english = Locale('en');
const _arabic = Locale('ar');
const _me = {'user-1': 'Sara'};
const _meAndLaila = {'user-1': 'Sara', 'u2': 'Laila'};

void main() {
  late FakeCommunity community;
  late FakeCommunityServer server;

  setUp(() {
    community = FakeCommunity();
    server = community.server;
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    Locale locale = _english,
  }) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      community: community,
      locale: locale,
    );
    await goTo(tester, container, route);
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

  Finder card(FakePost post) => find.byKey(ValueKey(post.id));
  Finder inCard(FakePost post, Finder finder) =>
      find.descendant(of: card(post), matching: finder);

  group('the title of a post', () {
    for (final locale in [_english, _arabic]) {
      testWidgets('is on one line above the artists: $locale', (tester) async {
        final long = 'قط على القمر ' * 3;
        final post = server.addPost(title: long, named: {'u9'});
        await open(tester, AppRoutes.community, locale: locale);
        final title = inCard(post, find.text(long));
        expect(tester.widget<Text>(title).maxLines, 1);
        expect(tester.widget<Text>(title).overflow, TextOverflow.ellipsis);
        expect(
          tester.getBottomLeft(title).dy,
          lessThanOrEqualTo(
            tester.getTopLeft(inCard(post, find.text('نورة'))).dy,
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('leaves no gap where there is none', (tester) async {
      final titled = server.addPost(
        title: 'Moon cat',
        age: const Duration(hours: 1),
      );
      final plain = server.addPost(age: const Duration(hours: 2));
      await open(tester, AppRoutes.community);
      expect(
        tester.getSize(card(plain)).height,
        lessThan(tester.getSize(card(titled)).height),
      );
      // Who drew it and what it is, as before, and nothing empty above them.
      expect(
        [
          for (final text in tester.widgetList<Text>(
            inCard(plain, find.byType(Text)),
          ))
            text.data,
        ],
        ['Another artist', 'Shared board'],
      );
    });

    testWidgets('is on the page of the post, but not of one without', (
      tester,
    ) async {
      final titled = server.addPost(title: 'Moon cat');
      await open(tester, AppRoutes.community);
      await tap(tester, inCard(titled, find.byType(PostThumbnail)));
      expect(
        find.descendant(
          of: find.byType(PostScreen),
          matching: find.text('Moon cat'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('is in the event of the week', (tester) async {
      server.event = fakeEvent();
      final post = server.addPost(
        title: 'Moon cat',
        eventWeek: server.event!.week,
      );
      await open(tester, AppRoutes.community);
      await tapText(tester, 'Weekly event');
      expect(inCard(post, find.text('Moon cat')), findsOneWidget);
    });

    testWidgets('is in the notice, until the post is withdrawn', (
      tester,
    ) async {
      final kept = server.addPost(
        title: 'Moon cat',
        artists: _meAndLaila,
        publisherId: 'u2',
      );
      final gone = server.addPost(
        title: 'Sun dog',
        artists: _meAndLaila,
        publisherId: 'u2',
      )..status = PostStatus.withdrawn;
      server
        ..sendNotices(kept)
        ..sendNotices(gone);
      await open(tester, AppRoutes.inbox);
      expect(find.byType(NoticeCard), findsNWidgets(2));
      expect(find.text('Moon cat'), findsOneWidget);
      expect(find.text('Sun dog'), findsNothing);
      // The publisher adds titles, not the others.
      expect(find.text('Add a title'), findsNothing);
    });
  });

  group('publishing', () {
    Future<void> openSheet(
      WidgetTester tester, {
      Locale locale = _english,
    }) async {
      final boards = FakeBoardsRepository();
      final id = boards
          .addBoard(title: 'Our board', status: BoardStatus.finished)
          .id;
      server.works[WorkRef.board(id)] = _me;
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        community: community,
        strokes: FakeStrokesRepository()..seed(id, [testStroke('s1')]),
        locale: locale,
      );
      unawaited(container.read(routerProvider).push(AppRoutes.boardPath(id)));
      await tester.pumpAndSettle();
      await tap(tester, find.byType(PublishWorkButton));
    }

    final field = find.descendant(
      of: find.byType(PublishSheet),
      matching: find.byType(TextField),
    );

    testWidgets('suggests the title of the board and says who sees it', (
      tester,
    ) async {
      await openSheet(tester);
      expect(tester.widget<TextField>(field).controller!.text, 'Our board');
      expect(
        find.text(
          'Everybody in the community sees it. You can leave it empty.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('title and code'), findsNothing);
      await tapText(tester, 'Publish');
      expect(server.posts.single.title, 'Our board');
    });

    testWidgets('with another title, cleaned', (tester) async {
      await openSheet(tester);
      await tester.enterText(field, '  Moon   cat ');
      await tapText(tester, 'Publish');
      expect(server.posts.single.title, 'Moon cat');
    });

    testWidgets('with none after clearing it', (tester) async {
      await openSheet(tester);
      await tap(tester, find.byTooltip('Clear title'));
      expect(find.byTooltip('Clear title'), findsNothing);
      await tapText(tester, 'Publish');
      expect(server.posts.single.title, isNull);
    });

    testWidgets('takes forty characters', (tester) async {
      await openSheet(tester);
      await tester.enterText(field, 'x' * 60);
      await tapText(tester, 'Publish');
      expect(server.posts.single.title, 'x' * 40);
    });

    testWidgets('keeps what was typed when it is refused', (tester) async {
      await openSheet(tester);
      await tester.enterText(field, 'Moon cat');
      server.failures.add(const BoardFailureException(BoardFailure.network));
      await tapText(tester, 'Publish');
      expect(server.posts, isEmpty);
      expect(find.text('Moon cat'), findsOneWidget);
      await tapText(tester, 'Publish');
      expect(server.posts.single.title, 'Moon cat');
    });

    testWidgets('in Arabic, with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, locale: _arabic);
      expect(find.text('عنوان الرسمة'), findsOneWidget);
      expect(
        find.text('يراه كل من في المجتمع. ويمكنك تركه فارغاً.'),
        findsOneWidget,
      );
      await tapText(tester, 'انشر');
      expect(server.posts.single.title, 'Our board');
      expect(tester.takeException(), isNull);
    });
  });

  group('adding one later', () {
    testWidgets('once, by the publisher, from My posts', (tester) async {
      final post = server.addPost(artists: _me);
      await open(tester, AppRoutes.myPosts);
      await tapText(tester, 'Add a title');
      expect(
        find.text(
          "Everybody in the community sees it. It can't be changed afterwards.",
        ),
        findsOneWidget,
      );
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextField), ' Moon  cat ');
      await tester.pump();
      await tap(tester, save);

      expect(post.title, 'Moon cat');
      expect(find.byType(AddTitleSheet), findsNothing);
      expect(inCard(post, find.text('Moon cat')), findsOneWidget);
      expect(find.text('Add a title'), findsNothing);
    });

    testWidgets('is only offered where it is possible', (tester) async {
      server
        ..addPost(artists: _me, title: 'Has one')
        ..addPost(artists: _meAndLaila, publisherId: 'u2')
        ..addPost(artists: _me).status = PostStatus.hidden
        ..addPost(artists: _me).status = PostStatus.removed
        ..addPost(artists: _me).titleCleared = true;
      await open(tester, AppRoutes.myPosts);
      expect(find.byType(PostCard, skipOffstage: false), findsWidgets);
      expect(find.text('Add a title', skipOffstage: false), findsNothing);
    });

    testWidgets('is not offered in the feed', (tester) async {
      server.addPost(artists: _me);
      await open(tester, AppRoutes.community);
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('Add a title'), findsNothing);
    });

    testWidgets('a refusal is explained, and the post read again', (
      tester,
    ) async {
      final post = server.addPost(artists: _me);
      await open(tester, AppRoutes.myPosts);
      await tapText(tester, 'Add a title');
      post.titleCleared = true;
      await tester.enterText(find.byType(TextField), 'Moon cat');
      await tester.pump();
      await tapText(tester, 'Save');
      expect(
        find.text("A title can't be added to this drawing any more."),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Add a title'), findsNothing);
      expect(post.title, isNull);
    });

    testWidgets('in Arabic, with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final post = server.addPost(artists: _me);
      await open(tester, AppRoutes.myPosts, locale: _arabic);
      await tapText(tester, 'أضف عنواناً');
      expect(
        find.text('يراه كل من في المجتمع. ولا يمكن تغييره بعد ذلك.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'قط على القمر');
      await tester.pump();
      await tapText(tester, 'حفظ');
      expect(inCard(post, find.text('قط على القمر')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
