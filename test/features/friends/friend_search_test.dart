import 'dart:async';

import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/friends/domain/friends.dart';
import 'package:doodle_rooms/features/friends/presentation/friend_search_view.dart';
import 'package:doodle_rooms/features/friends/presentation/person_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_friends.dart';
import '../../helpers/pump_app.dart';

final _laila = fakePerson('u2', 'Laila', username: 'laila');
final _omar = fakePerson('u3', 'Omar', username: 'omar');
final _lama = fakePerson('u4', 'Lama', username: 'lama_l');

void main() {
  late FakeAuthRepository auth;
  late FakeFriendsRepository friends;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    friends = FakeFriendsRepository()..others.addAll([_laila, _omar, _lama]);
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    final container = await pumpApp(
      tester,
      repository: auth,
      friends: friends,
      locale: locale,
    );
    auth.accountCalls.clear();
    await goTo(tester, container, AppRoutes.friends);
    return container;
  }

  /// Types without waiting for the search.
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await type(tester, text);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Finder inResults(Finder finder) =>
      find.descendant(of: find.byType(FriendSearchResults), matching: finder);

  group('the search', () {
    testWidgets('waits for two characters and a pause, and sends nothing', (
      tester,
    ) async {
      friends.friends.add(_omar);
      await open(tester);
      await search(tester, 'l');
      await search(tester, '@l');
      expect(friends.searches, isEmpty);
      expect(find.text('Omar'), findsOneWidget);

      await type(tester, 'la');
      await tester.pump(const Duration(milliseconds: 300));
      await type(tester, 'lai');
      await tester.pump(const Duration(milliseconds: 349));
      expect(friends.searches, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(friends.searches, ['lai']);
      expect(inResults(find.text('Laila')), findsOneWidget);
      expect(inResults(find.text('@laila')), findsOneWidget);
      expect(friends.changes, isEmpty);

      // Spaces and an @ are the same text.
      await search(tester, ' @lai ');
      expect(friends.searches, ['lai']);
    });

    testWidgets('the key of the keyboard searches at once', (tester) async {
      await open(tester);
      await type(tester, 'laila');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(friends.searches, ['laila']);
      await tester.pump(const Duration(seconds: 1));
      expect(friends.searches, ['laila']);
      expect(friends.changes, isEmpty);
    });

    testWidgets('takes the place of the lists until it is cleared', (
      tester,
    ) async {
      friends
        ..friends.add(_omar)
        ..receiveRequest(_lama);
      await open(tester);
      expect(find.byTooltip('Clear search'), findsNothing);
      await search(tester, 'laila');
      expect(find.text('Omar'), findsNothing);
      expect(find.text('Requests'), findsNothing);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Omar'), findsOneWidget);
      expect(find.text('Requests'), findsOneWidget);
      expect(find.text('Laila'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    });

    testWidgets('a late answer does not replace a newer one', (tester) async {
      friends.searchGates['laila'] = Completer();
      await open(tester);
      await type(tester, 'laila');
      await tester.pump(const Duration(milliseconds: 350));
      expect(inResults(find.byType(CircularProgressIndicator)), findsOneWidget);
      await search(tester, 'omar');
      expect(friends.searches, ['laila', 'omar']);
      expect(inResults(find.text('Omar')), findsOneWidget);

      friends.searchGates['laila']!.complete();
      await tester.pumpAndSettle();
      expect(inResults(find.text('Omar')), findsOneWidget);
      expect(find.text('Laila'), findsNothing);
    });

    testWidgets('nor does it come back after clearing or leaving', (
      tester,
    ) async {
      friends.searchGates['laila'] = Completer();
      final container = await open(tester);
      await type(tester, 'laila');
      await tester.pump(const Duration(milliseconds: 350));
      await type(tester, '');
      friends.searchGates['laila']!.complete();
      await tester.pumpAndSettle();
      expect(find.text('No friends yet'), findsOneWidget);
      expect(find.text('Laila'), findsNothing);

      friends.searchGates['omar'] = Completer();
      await type(tester, 'omar');
      await goTo(tester, container, AppRoutes.home);
      await tester.pump(const Duration(seconds: 1));
      friends.searchGates['omar']!.complete();
      await tester.pumpAndSettle();
      await goTo(tester, container, AppRoutes.friends);
      expect(find.text('No friends yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('says when there is nobody', (tester) async {
      await open(tester);
      await search(tester, 'nobody');
      expect(find.text('Nobody found'), findsOneWidget);
      expect(find.textContaining('full username'), findsOneWidget);
    });

    testWidgets('an error can be tried again', (tester) async {
      friends.searchFailures.add(
        const BoardFailureException(BoardFailure.network),
      );
      await open(tester);
      await search(tester, 'laila');
      expect(find.text("Couldn't search"), findsOneWidget);
      await tapText(tester, 'Try again');
      expect(inResults(find.text('Laila')), findsOneWidget);
    });

    testWidgets('the limit is explained and the last results stay', (
      tester,
    ) async {
      await open(tester);
      await search(tester, 'laila');
      friends.searchFailures.add(
        const BoardFailureException(
          BoardFailure.tooManySearches,
          null,
          Duration(seconds: 30),
        ),
      );
      await search(tester, 'lailaa');
      expect(
        find.text('Too many searches. Try again in 1 minute.'),
        findsOneWidget,
      );
      expect(inResults(find.text('Laila')), findsOneWidget);

      await search(tester, 'omar');
      expect(find.textContaining('Too many searches'), findsNothing);
      expect(inResults(find.text('Omar')), findsOneWidget);
    });

    testWidgets('only the username is shown of who is hidden', (tester) async {
      friends.hidden.add('omar');
      await open(tester);
      await search(tester, 'oma');
      expect(find.text('Nobody found'), findsOneWidget);
      await search(tester, 'omar');
      expect(inResults(find.text('@omar')), findsOneWidget);
      expect(find.text('Omar'), findsNothing);
      final circle = tester.widget<AvatarView>(
        inResults(find.byType(AvatarView)),
      );
      expect(circle.name, isEmpty);
      expect(circle.color, AppColors.outline);
      expect(circle.frame, isNull);

      await tapText(tester, 'Add');
      expect(friends.changes, ['ask @omar']);
      expect(find.text('Request sent'), findsOneWidget);
      expect(find.text('Omar'), findsNothing);
    });
  });

  group('the button of a result', () {
    testWidgets('sends a request, and takes it back after a question', (
      tester,
    ) async {
      await open(tester);
      await search(tester, 'la');
      expect(inResults(find.text('Add')), findsNWidgets(2));
      final row = find.widgetWithText(PersonRow, 'Laila');
      Finder ofLaila(String text) =>
          find.descendant(of: row, matching: find.text(text));

      await tester.tap(ofLaila('Add'));
      await tester.pumpAndSettle();
      expect(friends.changes, ['ask @laila']);
      expect(ofLaila('Request sent'), findsOneWidget);
      // The others stay, and nothing was searched again.
      expect(inResults(find.text('Add')), findsOneWidget);
      expect(friends.searches, ['la']);

      await tester.tap(ofLaila('Request sent'));
      await tester.pumpAndSettle();
      expect(find.text('Withdraw your request to Laila?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(friends.changes, hasLength(1));
      expect(ofLaila('Request sent'), findsOneWidget);

      await tester.tap(ofLaila('Request sent'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Withdraw');
      expect(friends.changes.last, startsWith('cancel'));
      expect(friends.sent, isEmpty);
      expect(ofLaila('Add'), findsOneWidget);
    });

    testWidgets('makes friends at once when they had asked meanwhile', (
      tester,
    ) async {
      await open(tester);
      await search(tester, 'omar');
      friends.receiveRequest(_omar);
      await tapText(tester, 'Add');
      expect(inResults(find.text('Friend')), findsOneWidget);
      expect(friends.friends.single.userId, 'u3');
    });

    testWidgets('accepts a request', (tester) async {
      friends.receiveRequest(_omar);
      await open(tester);
      await search(tester, 'omar');
      await tapText(tester, 'Accept');
      expect(friends.changes.single, endsWith('true'));
      expect(inResults(find.text('Friend')), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('is only a word for a friend', (tester) async {
      friends.friends.add(_omar);
      await open(tester);
      await search(tester, 'omar');
      expect(inResults(find.text('Friend')), findsOneWidget);
      expect(inResults(find.bySubtype<ButtonStyleButton>()), findsNothing);
    });

    testWidgets('explains a refusal, and keeps the row', (tester) async {
      friends.failures.add(
        const BoardFailureException(
          BoardFailure.requestLimit,
          null,
          Duration(hours: 5),
        ),
      );
      await open(tester);
      await search(tester, 'omar');
      await tapText(tester, 'Add');
      expect(
        find.text('You can send 20 requests a day. Try again in 5 hours.'),
        findsOneWidget,
      );
      expect(inResults(find.text('Add')), findsOneWidget);
    });

    testWidgets('looks again when the result was out of date', (tester) async {
      friends.receiveRequest(_omar);
      await open(tester);
      await search(tester, 'omar');
      friends.received.clear();
      await tapText(tester, 'Accept');
      expect(find.text('This request is no longer there.'), findsOneWidget);
      expect(friends.searches, ['omar', 'omar']);
      expect(inResults(find.text('Add')), findsOneWidget);
    });
  });

  group('in Arabic', () {
    testWidgets('every state has its words, and usernames run from the left', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      friends
        ..others.addAll([
          fakePerson(
            'a1',
            'اسم طويل جدًا لا يتسع له السطر',
            username: 'x' * 20,
          ),
          fakePerson('a2', 'سارة', username: 'xx_2'),
          fakePerson('a5', 'مخفي', username: 'xx'),
        ])
        ..hidden.add('xx')
        ..friends.add(fakePerson('a3', 'نور', username: 'xx_3'))
        ..receiveRequest(fakePerson('a4', 'زيد', username: 'xx_4'))
        ..sent.add((id: 'r', userId: 'a2', username: 'xx_2'));
      await open(tester, locale: const Locale('ar'));
      expect(find.text('البحث عن مستخدم'), findsOneWidget);
      expect(find.text('اسم المستخدم أو الاسم'), findsOneWidget);
      await search(tester, 'xx');
      for (final text in ['أُرسل الطلب', 'قبول', 'صديق']) {
        expect(inResults(find.text(text)), findsOneWidget, reason: text);
      }
      expect(inResults(find.text('إضافة')), findsNWidgets(2));
      for (final name in ['xx', 'xx_2', 'xx_3', 'xx_4']) {
        expect(
          tester.widget<Text>(inResults(find.text('@$name'))).textDirection,
          TextDirection.ltr,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the field follows the text', (tester) async {
      await open(tester, locale: const Locale('ar'));
      TextField field() => tester.widget(find.byType(TextField));
      expect(field().textDirection, isNull);
      await type(tester, '@xx_');
      expect(field().textDirection, TextDirection.ltr);
      expect(field().textAlign, TextAlign.right);
      await type(tester, 'ليلى');
      expect(field().textDirection, isNull);
      await search(tester, 'لا أحد');
      expect(find.text('لا نتائج'), findsOneWidget);
    });
  });

  group('the question', () {
    const question = 'May others find you by searching your name?';

    setUp(() => auth = FakeAuthRepository.signedIn(discoverable: null));

    for (final (answer, value) in [('Yes', true), ('No', false)]) {
      testWidgets('is asked once: $answer', (tester) async {
        final container = await open(tester);
        expect(find.text(question), findsOneWidget);
        expect(
          find.text('You can change this later in your account.'),
          findsOneWidget,
        );
        await tapText(tester, answer);
        expect(auth.accountCalls, ['discoverable $value']);
        expect(find.text(question), findsNothing);

        await goTo(tester, container, AppRoutes.home);
        await goTo(tester, container, AppRoutes.friends);
        expect(find.text(question), findsNothing);
      });
    }

    testWidgets('closed without an answer it comes back next time', (
      tester,
    ) async {
      final container = await open(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(auth.accountCalls, isEmpty);
      expect(auth.profiles['user-1']!.discoverable, isNull);

      await goTo(tester, container, AppRoutes.home);
      await goTo(tester, container, AppRoutes.friends);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('has two answers that look the same', (tester) async {
      await open(tester);
      final buttons = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      expect(buttons, findsNWidgets(2));
      expect(find.byType(OutlinedButton), findsNWidgets(2));
      expect(tester.getSize(buttons.first), tester.getSize(buttons.last));
    });

    testWidgets('is asked again when saving failed', (tester) async {
      final container = await open(tester);
      auth.accountFailure = AuthFailure.network;
      await tapText(tester, 'Yes');
      expect(find.textContaining('No connection.'), findsOneWidget);
      await goTo(tester, container, AppRoutes.home);
      await goTo(tester, container, AppRoutes.friends);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('is not asked elsewhere', (tester) async {
      final container = await pumpApp(
        tester,
        repository: auth,
        friends: friends,
        locale: const Locale('en'),
      );
      for (final route in [
        AppRoutes.home,
        AppRoutes.profile,
        AppRoutes.account,
      ]) {
        await goTo(tester, container, route);
        expect(find.text(question), findsNothing, reason: route);
      }
    });

    testWidgets('in Arabic, with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, locale: const Locale('ar'));
      expect(
        find.text('هل تسمح للآخرين بالعثور عليك عند البحث عن اسمك؟'),
        findsOneWidget,
      );
      await tapText(tester, 'نعم');
      expect(auth.accountCalls, ['discoverable true']);
      expect(tester.takeException(), isNull);
    });
  });

  test('a relation is changed without the old request', () {
    const user = FoundUser(
      username: 'omar',
      relation: Relation.received,
      requestId: 'r1',
    );
    final friend = user.withRelation(Relation.friend);
    expect((friend.relation, friend.requestId), (Relation.friend, null));
  });
}
