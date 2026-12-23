import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/domain/weekly_event.dart';
import 'package:doodle_rooms/features/community/presentation/event_views.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/l10n/app_localizations_ar.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_community.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/mock_rpc.dart';
import '../../helpers/pump_app.dart';

void main() {
  test('time left counts by the clock of the server', () {
    final current = CurrentEvent.fromJson({
      'server_now': '2026-12-27T21:30:00+00:00',
      'event': {
        'week': '2026-12-21',
        'text_ar': 'أ',
        'text_en': 'A',
        'starts_at': '2026-12-21T00:00:00+00:00',
        'ends_at': '2026-12-28T00:00:00+00:00',
      },
      // This device is three hours ahead.
    }, now: DateTime.utc(2026, 12, 28, 0, 30))!;
    final now = DateTime.utc(2026, 12, 28, 0, 30);
    expect(current.timeLeft(now: now), const Duration(hours: 2, minutes: 30));
    expect(current.isOver(now: now), isFalse);
    expect(current.isOver(now: now.add(const Duration(hours: 3))), isTrue);
  });

  test('texts for the time left and past weeks, in both languages', () {
    final en = AppLocalizationsEn();
    final ar = AppLocalizationsAr();
    expect(en.eventTimeLeft(const Duration(days: 5, hours: 3)), '5 days left');
    expect(en.eventTimeLeft(const Duration(days: 1)), '1 day left');
    expect(en.eventTimeLeft(const Duration(hours: 23)), '23 hours left');
    expect(
      en.eventTimeLeft(const Duration(minutes: 59)),
      'Less than an hour left',
    );
    expect(ar.eventTimeLeft(const Duration(days: 2)), 'بقي يومان');
    expect(ar.eventTimeLeft(const Duration(hours: 3)), 'بقيت 3 ساعات');

    final past = fakeEvent(left: const Duration(days: -8));
    expect(en.eventWeeksAgo(past.weeksAgo()), '2 weeks ago');
    expect(ar.eventWeeksAgo(past.weeksAgo()), 'قبل أسبوعين');
    expect(
      en.eventWeeksAgo(fakeEvent(left: const Duration(hours: -1)).weeksAgo()),
      'Last week',
    );
  });

  group('SupabaseCommunityRepository', () {
    final answers = jsonDecode(
      File('test/features/community/server_event_answers.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    late MockRpc rpc;
    late SupabaseCommunityRepository repository;

    setUp(() {
      rpc = MockRpc();
      repository = SupabaseCommunityRepository(rpc.client);
    });

    test('reads the current event, and that there is none', () async {
      rpc.answer = answers['current'];
      final current = (await repository.currentEvent())!;
      expect(current.event.week, '2026-12-21');
      expect(current.event.theme.en, 'A window to somewhere else');
      expect(current.event.endsAt, DateTime.utc(2026, 12, 28));
      expect(rpc.calls.single.function, 'get_weekly_event');

      rpc.answer = {
        ...answers['current'] as Map<String, dynamic>,
        'event': null,
      };
      expect(await repository.currentEvent(), isNull);
    });

    test('reads its posts, a page at a time', () async {
      rpc.answer = answers['posts'];
      const list = PostList.event('2026-12-21');
      final post = (await repository.fetchPosts(list)).single;
      expect(post.credits.single.name, 'sara');
      expect(rpc.calls.single.function, 'get_event_posts');
      expect(rpc.calls.single.params, {'p_week': '2026-12-21', 'p_limit': 10});

      await repository.fetchPosts(list, after: post);
      expect(rpc.calls.last.params, {
        'p_week': '2026-12-21',
        'p_limit': 10,
        'p_before_created_at': post.createdAt.toIso8601String(),
        'p_before_id': post.id,
      });
    });

    test('reads the past events after the last one', () async {
      rpc.answer = answers['past'];
      final past = (await repository.pastEvents()).single;
      expect(past.week, '2026-12-14');
      expect(rpc.calls.single.params, {'p_limit': kPastEventsPageSize});
      await repository.pastEvents(after: past);
      expect(rpc.calls.last.params['p_before'], '2026-12-14');
    });

    test('names an event when publishing only if one was chosen', () async {
      const work = WorkRef.board('b1');
      await repository.publish(work, showName: false);
      expect(rpc.calls.last.params.keys, isNot(contains('p_event_week')));
      expect(rpc.calls.last.params.keys, isNot(contains('p_title')));
      await repository.publish(work, showName: false, title: 'Moon cat');
      expect(rpc.calls.last.params['p_title'], 'Moon cat');
      await repository.publish(work, showName: false, eventWeek: '2026-12-21');
      expect(rpc.calls.last.params['p_event_week'], '2026-12-21');

      rpc.fail('event_over');
      await expectLater(
        repository.publish(work, showName: false, eventWeek: '2026-12-14'),
        throwsA(
          isA<BoardFailureException>().having(
            (e) => e.failure,
            'failure',
            BoardFailure.eventOver,
          ),
        ),
      );
    });
  });

  group('the tab', () {
    late FakeCommunity community;
    late FakeCommunityServer server;

    setUp(() {
      community = FakeCommunity();
      server = community.server..event = fakeEvent();
    });

    Future<ProviderContainer> open(
      WidgetTester tester, {
      bool guest = false,
      Locale locale = const Locale('en'),
      String tab = 'Weekly event',
    }) async {
      final container = await pumpApp(
        tester,
        repository: guest
            ? FakeAuthRepository()
            : FakeAuthRepository.signedIn(),
        community: community,
        locale: locale,
      );
      await goTo(tester, container, AppRoutes.community);
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('has the theme, the time left and only its posts', (
      tester,
    ) async {
      server
        ..addPost()
        ..addPost(
          eventWeek: '2026-12-21',
          artists: {'u8': 'هدى'},
          named: {'u8'},
        )
        ..addPost(eventWeek: '2026-12-14');
      await open(tester);
      expect(find.text('What the moon sees'), findsOneWidget);
      expect(find.text('5 days left'), findsOneWidget);
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('هدى'), findsOneWidget);
      expect(find.text('Past events'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is open to guests, but not its past', (tester) async {
      server.addPost(eventWeek: '2026-12-21');
      await open(
        tester,
        guest: true,
        locale: const Locale('ar'),
        tab: 'فعالية الأسبوع',
      );
      expect(find.text('ما يراه القمر'), findsOneWidget);
      expect(find.text('موضوع هذا الأسبوع'), findsOneWidget);
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('فعاليات سابقة'), findsNothing);
    });

    testWidgets('says that nobody took part yet', (tester) async {
      await open(tester);
      expect(find.text('What the moon sees'), findsOneWidget);
      expect(find.text('No drawings yet'), findsOneWidget);
    });

    testWidgets('says that there is no event', (tester) async {
      server.event = null;
      await open(tester);
      expect(find.text('No event right now'), findsOneWidget);
      expect(find.text('Past events'), findsOneWidget);
    });

    testWidgets('an error can be tried again', (tester) async {
      server.eventFailure = BoardFailure.network;
      await open(tester);
      expect(find.text("Couldn't load the event"), findsOneWidget);
      server.eventFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('What the moon sees'), findsOneWidget);
    });

    testWidgets('past events open with their posts', (tester) async {
      server.pastEvents.add(
        fakeEvent(week: '2026-12-14', left: const Duration(days: -1)),
      );
      server.addPost(eventWeek: '2026-12-14');
      await open(tester);
      await tester.tap(find.text('Past events'));
      await tester.pumpAndSettle();
      expect(find.byType(PastEventsScreen), findsOneWidget);
      expect(find.text('Last week'), findsOneWidget);
      await tester.tap(find.text('What the moon sees'));
      await tester.pumpAndSettle();
      expect(find.byType(EventPostsScreen), findsOneWidget);
      expect(find.byType(PostCard), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(EventPostsScreen), findsNothing);
      expect(find.byType(PastEventsScreen), findsOneWidget);
    });

    testWidgets('there may be none, or more than a page of them', (
      tester,
    ) async {
      final container = await open(tester);
      await goTo(tester, container, AppRoutes.pastEvents);
      expect(find.text('No past events yet'), findsOneWidget);

      for (var i = 1; i <= kPastEventsPageSize + 1; i++) {
        server.pastEvents.add(
          fakeEvent(
            week: 'week-$i',
            left: Duration(days: -7 * i),
          ),
        );
      }
      await goTo(tester, container, AppRoutes.community);
      await goTo(tester, container, AppRoutes.pastEvents);
      await tester.scrollUntilVisible(find.text('Show older ones'), 400);
      await tester.ensureVisible(find.text('Show older ones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show older ones'));
      await tester.pumpAndSettle();
      expect(find.text('Show older ones'), findsNothing);
      await tester.scrollUntilVisible(find.text('22 weeks ago'), 200);
    });
  });

  group('publishing', () {
    late FakeCommunity community;
    late FakeCommunityServer server;

    setUp(() {
      community = FakeCommunity();
      server = community.server..event = fakeEvent();
    });

    Future<void> openSheet(WidgetTester tester) async {
      final boards = FakeBoardsRepository();
      final id = boards.addBoard(status: BoardStatus.finished).id;
      server.works[WorkRef.board(id)] = {'user-1': 'سارة'};
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        community: community,
        strokes: FakeStrokesRepository()..seed(id, [testStroke('s1')]),
        locale: const Locale('en'),
      );
      unawaited(container.read(routerProvider).push(AppRoutes.boardPath(id)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish to the community'));
      await tester.pumpAndSettle();
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    const join = "Add it to this week's event";

    testWidgets('leaves the event out unless it is chosen', (tester) async {
      await openSheet(tester);
      expect(find.text(join), findsOneWidget);
      expect(find.text('What the moon sees'), findsOneWidget);
      await tapText(tester, 'Publish');
      expect(server.posts.single.eventWeek, isNull);
    });

    testWidgets('takes part in it', (tester) async {
      await openSheet(tester);
      await tapText(tester, join);
      await tapText(tester, 'Publish');
      expect(server.posts.single.eventWeek, '2026-12-21');
    });

    testWidgets('does not offer an event that is over, or none', (
      tester,
    ) async {
      server.event = fakeEvent(left: const Duration(seconds: -1));
      await openSheet(tester);
      expect(find.text(join), findsNothing);
      await tapText(tester, 'Publish');
      expect(server.posts, hasLength(1));
    });

    testWidgets('the week may end meanwhile: nothing is chosen for the user', (
      tester,
    ) async {
      await openSheet(tester);
      await tapText(tester, join);
      server.event = fakeEvent(week: '2026-12-28');
      await tapText(tester, 'Publish');
      expect(server.posts, isEmpty);
      expect(find.textContaining('This event is over.'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, join))
            .value,
        isFalse,
      );
      await tapText(tester, 'Publish');
      expect(server.posts.single.eventWeek, isNull);
    });
  });
}
