import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/widgets/circle_icon_button.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/board_room_screen.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/friends/presentation/friends_screen.dart';
import 'package:doodle_rooms/features/friends/presentation/invite_friends_sheet.dart';
import 'package:doodle_rooms/features/friends/presentation/person_widgets.dart';
import 'package:doodle_rooms/features/profile/presentation/profile_screen.dart';
import 'package:doodle_rooms/features/progress/presentation/member_profile_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_friends.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/pump_app.dart';

final _laila = fakePerson('u2', 'Laila', username: 'laila');
final _omar = fakePerson('u3', 'Omar', username: 'omar');

void main() {
  late FakeFriendsRepository friends;
  late FakeBoardsRepository boards;
  late FakeProgressRepository progress;

  setUp(() {
    friends = FakeFriendsRepository();
    boards = FakeBoardsRepository();
    progress = FakeProgressRepository();
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String location, {
    Locale locale = const Locale('en'),
    bool guest = false,
  }) async {
    final container = await pumpApp(
      tester,
      repository: guest ? FakeAuthRepository() : FakeAuthRepository.signedIn(),
      boards: boards,
      friends: friends,
      progress: progress,
      locale: locale,
    );
    await goTo(tester, container, location);
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  Finder confirm(String text) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, text),
  );

  group('the badge', () {
    testWidgets('counts requests and invites, and opens the friends', (
      tester,
    ) async {
      friends
        ..receiveRequest(_omar)
        ..receiveInvite(boards.addBoard(boardMembers: []), _laila);
      await open(tester, AppRoutes.home);
      final button = find.byWidgetPredicate(
        (w) => w is CircleIconButton && w.icon == Icons.group_outlined,
      );
      expect(tester.widget<CircleIconButton>(button).badgeCount, 2);
      expect(
        find.bySemanticsLabel('Friends, 2 waiting for an answer'),
        findsOneWidget,
      );
      await tap(tester, button);
      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('is on the profile too', (tester) async {
      friends.receiveRequest(_omar);
      await open(tester, AppRoutes.profile);
      expect(
        find.descendant(of: find.byType(FriendsTile), matching: find.text('1')),
        findsOneWidget,
      );
      await tap(tester, find.byType(FriendsTile));
      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('guests have no friends', (tester) async {
      final container = await open(tester, AppRoutes.home, guest: true);
      expect(find.byIcon(Icons.group_outlined), findsNothing);
      await goTo(tester, container, AppRoutes.friends);
      expect(find.byType(FriendsScreen), findsNothing);
    });

    testWidgets('home works when friends do not load', (tester) async {
      friends.readFailure = BoardFailure.unknown;
      await open(tester, AppRoutes.home);
      expect(find.byIcon(Icons.group_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('adding by username', () {
    Future<void> add(WidgetTester tester, String username) async {
      await tester.enterText(find.byType(TextField), username);
      await tap(tester, find.byTooltip('Add friend'));
    }

    testWidgets('sends a request, however the name is written', (tester) async {
      friends.others.add(_laila);
      await open(tester, AppRoutes.friends);
      expect(find.text('No friends yet'), findsOneWidget);
      await add(tester, ' @Laila ');
      expect(friends.changes, ['ask @laila']);
      expect(find.text('Request sent.'), findsOneWidget);
      expect(find.text('Waiting for an answer'), findsOneWidget);
      expect(find.text('@laila'), findsOneWidget);
      // They have not agreed to show their name.
      expect(find.text('Laila'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      await tapText(tester, 'Cancel request');
      expect(find.text('@laila'), findsNothing);
    });

    testWidgets('makes friends at once when they had asked too', (
      tester,
    ) async {
      friends.receiveRequest(_omar);
      await open(tester, AppRoutes.friends);
      await add(tester, 'omar');
      expect(find.text("You're friends now."), findsOneWidget);
      expect(find.text('Requests'), findsNothing);
      expect(find.text('Omar'), findsOneWidget);
    });

    testWidgets('an unknown name is explained; an impossible one is not sent', (
      tester,
    ) async {
      await open(tester, AppRoutes.friends);
      const unavailable = "This user isn't available. Check the username.";
      await add(tester, 'nobody');
      expect(find.text(unavailable), findsOneWidget);
      expect(friends.changes, hasLength(1));

      await tester.enterText(find.byType(TextField), 'no');
      await tester.pump();
      expect(find.text(unavailable), findsNothing);
      for (final name in ['no', 'two words', 'ليلى']) {
        await add(tester, name);
        expect(find.text(unavailable), findsOneWidget, reason: name);
      }
      await add(tester, '  ');
      expect(friends.changes, hasLength(1));
    });

    testWidgets('a limit says how long to wait', (tester) async {
      friends.failures.add(
        const BoardFailureException(
          BoardFailure.requestLimit,
          null,
          Duration(hours: 5),
        ),
      );
      await open(tester, AppRoutes.friends);
      await add(tester, 'laila');
      expect(
        find.text('You can send 20 requests a day. Try again in 5 hours.'),
        findsOneWidget,
      );
    });
  });

  group('the lists', () {
    testWidgets('a request is accepted', (tester) async {
      friends.receiveRequest(_omar);
      await open(tester, AppRoutes.friends);
      expect(find.text('Requests'), findsOneWidget);
      await tapText(tester, 'Accept');
      expect(friends.friends.single.userId, 'u3');
      expect(find.text('Requests'), findsNothing);
      expect(find.text("You're friends now."), findsOneWidget);
    });

    testWidgets('or declined, without a word', (tester) async {
      friends.receiveRequest(_omar);
      await open(tester, AppRoutes.friends);
      await tapText(tester, 'Decline');
      expect(friends.changes.single, endsWith('false'));
      expect(find.text('Omar'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a request that is gone is explained, and leaves', (
      tester,
    ) async {
      friends.receiveRequest(_omar);
      await open(tester, AppRoutes.friends);
      friends.received.clear();
      await tapText(tester, 'Accept');
      expect(find.text('This request is no longer there.'), findsOneWidget);
      expect(find.text('Omar'), findsNothing);
    });

    testWidgets('a friend is removed only after a yes', (tester) async {
      friends.friends.add(_laila);
      await open(tester, AppRoutes.friends);
      await tap(tester, find.byTooltip('Actions for Laila'));
      await tapText(tester, 'Remove friend');
      expect(find.text('Remove Laila from your friends?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(friends.changes, isEmpty);

      await tap(tester, find.byTooltip('Actions for Laila'));
      await tapText(tester, 'Remove friend');
      await tap(tester, confirm('Remove'));
      expect(friends.friends, isEmpty);
      expect(find.text('No friends yet'), findsOneWidget);
    });

    testWidgets('a friend is blocked, and unblocked', (tester) async {
      friends.friends.add(_laila);
      await open(tester, AppRoutes.friends);
      await tap(tester, find.byTooltip('Actions for Laila'));
      await tapText(tester, 'Block');
      expect(find.textContaining("They aren't told."), findsOneWidget);
      await tap(tester, confirm('Block'));
      expect(find.text('Laila is blocked.'), findsOneWidget);
      expect(find.text('Blocked'), findsOneWidget);

      await tapText(tester, 'Unblock');
      expect(friends.blocked, isEmpty);
      // They are no friends again by that.
      expect(friends.friends, isEmpty);
      expect(find.text('Blocked'), findsNothing);
    });

    testWidgets('a friend opens with their level and achievements', (
      tester,
    ) async {
      friends.friends.add(_laila);
      await open(tester, AppRoutes.friends);
      await tapText(tester, 'Laila');
      final sheet = find.byType(PersonProfile);
      expect(
        find.descendant(of: sheet, matching: find.text('Level 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text("You're friends")),
        findsOneWidget,
      );
      expect(progress.calls.last, 'profile u2');

      await tap(
        tester,
        find.descendant(of: sheet, matching: find.text('Remove friend')),
      );
      await tap(tester, confirm('Remove'));
      expect(sheet, findsNothing);
      expect(find.text('No friends yet'), findsOneWidget);
    });

    testWidgets('an error can be tried again', (tester) async {
      friends
        ..friends.add(_laila)
        ..readFailure = BoardFailure.network;
      await open(tester, AppRoutes.friends);
      expect(find.text("Couldn't load your friends"), findsOneWidget);
      friends.readFailure = null;
      await tapText(tester, 'Try again');
      expect(find.text('Laila'), findsOneWidget);
    });

    testWidgets('everything at once fits in Arabic with large text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      friends
        ..friends.add(_laila)
        ..receiveRequest(_omar)
        ..receiveInvite(boards.addBoard(boardMembers: []), _laila)
        ..sent.add((id: 'r', userId: 'u4', username: 'x' * 20))
        ..blocked.add((
          userId: 'u5',
          username: 'y' * 20,
          displayName: 'اسم طويل جدًا لا يتسع له السطر',
        ));
      await open(tester, AppRoutes.friends, locale: const Locale('ar'));
      expect(find.text('دعوات إلى لوحات'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('المحظورون'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('an invite', () {
    testWidgets('opens the board', (tester) async {
      final board = boards.addBoard(
        title: 'Night garden',
        boardMembers: [FakeBoardsRepository.member('u2', 'Laila')],
      );
      friends.receiveInvite(board, _laila);
      await open(tester, AppRoutes.friends);
      expect(find.text('Board invites'), findsOneWidget);
      expect(find.text('Night garden'), findsOneWidget);
      expect(find.text('From Laila'), findsOneWidget);
      expect(find.text('1 of 4'), findsOneWidget);
      await tapText(tester, 'Join');
      expect(find.byType(BoardRoomScreen), findsOneWidget);
      expect(boards.joinCalls, [board.code]);
    });

    testWidgets('says why it does not', (tester) async {
      friends
        ..receiveInvite(boards.addBoard(boardMembers: []), _laila)
        ..failures.add(const BoardFailureException(BoardFailure.boardFull));
      await open(tester, AppRoutes.friends);
      await tapText(tester, 'Join');
      expect(find.byType(BoardRoomScreen), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('is declined', (tester) async {
      friends.receiveInvite(boards.addBoard(boardMembers: []), _laila);
      await open(tester, AppRoutes.friends);
      await tapText(tester, 'Decline');
      expect(friends.changes.single, startsWith('decline'));
      expect(find.text('Board invites'), findsNothing);
    });
  });

  group('in a room', () {
    Future<void> openRoom(
      WidgetTester tester, {
      BoardVisibility visibility = BoardVisibility.private,
      BoardStatus status = BoardStatus.active,
    }) async {
      final board = boards.addBoard(
        visibility: visibility,
        status: status,
        boardMembers: [
          FakeBoardsRepository.me,
          FakeBoardsRepository.member('u3', 'Omar'),
        ],
      );
      await open(tester, AppRoutes.boardPath(board.id));
    }

    Future<void> openMenu(WidgetTester tester) =>
        tap(tester, find.byIcon(Icons.more_vert_rounded));

    testWidgets('friends are invited to a private board', (tester) async {
      friends.friends.addAll([_laila, _omar]);
      await openRoom(tester);
      await openMenu(tester);
      await tapText(tester, 'Invite friends');
      expect(find.byType(InviteFriendsSheet), findsOneWidget);
      expect(
        find.text('An invite ends after 7 days, or with the board.'),
        findsOneWidget,
      );
      expect(find.text('On this board'), findsOneWidget);
      await tapText(tester, 'Invite');
      expect(friends.changes, ['invite u2']);
      expect(find.text('Invite'), findsNothing);
      expect(find.text('Invited'), findsOneWidget);
    });

    testWidgets('a refusal is explained', (tester) async {
      friends
        ..friends.add(_laila)
        ..failures.add(
          const BoardFailureException(BoardFailure.removedByAdmin),
        );
      await openRoom(tester);
      await openMenu(tester);
      await tapText(tester, 'Invite friends');
      await tapText(tester, 'Invite');
      expect(find.textContaining('Only an admin can invite'), findsOneWidget);
      expect(find.text('Invite'), findsOneWidget);
    });

    testWidgets('without friends it says how that works', (tester) async {
      await openRoom(tester);
      await openMenu(tester);
      await tapText(tester, 'Invite friends');
      expect(find.textContaining('Friends you add show up'), findsOneWidget);
    });

    testWidgets('not to a public board, nor to a finished one', (tester) async {
      await openRoom(tester, visibility: BoardVisibility.public);
      await openMenu(tester);
      expect(find.text('Invite friends'), findsNothing);

      await openRoom(tester, status: BoardStatus.finished);
      await openMenu(tester);
      expect(find.text('Invite friends'), findsNothing);
    });

    testWidgets('a member is added from their profile', (tester) async {
      friends.others.add(_omar);
      await openRoom(tester);
      await tap(tester, find.byType(MemberAvatar).last);
      await tapText(tester, 'Add friend');
      expect(friends.changes, ['ask u3']);
      expect(find.text('Waiting for an answer'), findsOneWidget);
      await tapText(tester, 'Cancel request');
      expect(find.text('Add friend'), findsOneWidget);
    });

    testWidgets('a member is blocked from their profile', (tester) async {
      friends.others.add(_omar);
      await openRoom(tester);
      await tap(tester, find.byType(MemberAvatar).last);
      await tapText(tester, 'Block');
      await tap(tester, confirm('Block'));
      expect(friends.blocked.single.userId, 'u3');
      expect(find.byType(PersonProfile), findsNothing);
      // The board they share stays.
      expect(find.byType(BoardRoomScreen), findsOneWidget);

      await tap(tester, find.byType(MemberAvatar).last);
      expect(find.text('Unblock'), findsOneWidget);
      expect(find.text('Add friend'), findsNothing);
    });

    testWidgets('a request is answered there too', (tester) async {
      friends.receiveRequest(_omar);
      await openRoom(tester);
      await tap(tester, find.byType(MemberAvatar).last);
      await tapText(tester, 'Accept');
      expect(find.text("You're friends"), findsOneWidget);
    });

    testWidgets('a refusal is explained in the profile', (tester) async {
      friends.failures.add(
        const BoardFailureException(BoardFailure.userUnavailable),
      );
      await openRoom(tester);
      await tap(tester, find.byType(MemberAvatar).last);
      await tapText(tester, 'Add friend');
      expect(find.textContaining("This user isn't available."), findsOneWidget);
    });

    testWidgets('the own profile has none of it', (tester) async {
      await openRoom(tester);
      await tap(tester, find.byType(MemberAvatar).first);
      expect(find.byType(PersonProfile), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PersonActions),
          matching: find.byType(TextButton),
        ),
        findsNothing,
      );
      expect(find.text('Add friend'), findsNothing);
    });
  });
}
