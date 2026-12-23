import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/board_messages.dart';
import 'package:doodle_rooms/features/friends/data/friends_repository.dart';
import 'package:doodle_rooms/features/friends/domain/friends.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:doodle_rooms/l10n/app_localizations_ar.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_rpc.dart';

void main() {
  // As a database with the migrations gave them.
  final answers = jsonDecode(
    File('test/features/friends/server_answers.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  late MockRpc rpc;
  late SupabaseFriendsRepository repository;

  setUp(() {
    rpc = MockRpc();
    repository = SupabaseFriendsRepository(rpc.client);
  });

  test('reads friends, requests and blocked people', () async {
    rpc.answer = answers['friends'];
    final list = await repository.fetchFriends();
    expect(list.friends.single.displayName, 'ليلى');
    expect(list.friends.single.username, 'laila');
    expect(list.friends.single.title, 'title_ink');
    expect(list.received.single.from.username, 'omar');
    expect(list.sent.single.username, 'nora');
    expect(list.blocked.single.username, 'ziad');
    expect(list.isEmpty, isFalse);

    expect(list.relationTo(list.friends.single.userId), Relation.friend);
    expect(
      list.relationTo(list.received.single.from.userId),
      Relation.received,
    );
    expect(list.relationTo(list.sent.single.userId), Relation.sent);
    expect(list.relationTo(list.blocked.single.userId), Relation.blocked);
    expect(list.relationTo('somebody'), Relation.none);
  });

  test('reads invites and joins with one', () async {
    rpc.answer = answers['invites'];
    final invite = (await repository.fetchInvites()).single;
    expect(invite.title, 'Board');
    expect(invite.type, BoardType.free);
    expect((invite.memberCount, invite.maxPlayers), (1, 4));
    expect(invite.isFull, isFalse);
    expect(invite.from.username, 'laila');

    rpc.answer = answers['accepted'];
    expect((await repository.acceptInvite(invite.id)).title, 'Board');
    expect(rpc.calls.last.function, 'accept_board_invite');
    expect(rpc.calls.last.params, {'p_invite_id': invite.id});
  });

  test('reads how many wait, and who was invited', () async {
    rpc.answer = answers['counts'];
    expect(await repository.countWaiting(), 2);
    rpc.answer = answers['invitedTo'];
    expect(await repository.invitedTo('b1'), hasLength(1));
  });

  test('reads who was found', () async {
    rpc.answer = answers['search'];
    final found = await repository.search('alex');
    expect(rpc.calls.single.function, 'search_users');
    expect(rpc.calls.single.params, {'p_query': 'alex'});
    expect(
      {for (final user in found) user.username: user.relation},
      {
        'alex': Relation.none,
        'alex_none': Relation.none,
        'alex_sent': Relation.sent,
        'alex_asked': Relation.received,
        'alex_friend': Relation.friend,
      },
    );
    FoundUser of(String name) => found.firstWhere((u) => u.username == name);
    // Found by the full username only: nothing else is known.
    expect(of('alex').person, isNull);
    expect(of('alex_friend').person!.frame, 'frame_sun');
    expect(of('alex_friend').person!.title, 'title_ink');
    expect(of('alex_asked').person!.displayName, 'ليلى');
    expect(of('alex_asked').requestId, isNotEmpty);
    expect(of('alex_sent').requestId, isNull);
  });

  test('a text to search for has two characters, without spaces and an @', () {
    for (final (text, query) in [
      ('', ''),
      ('a', ''),
      (' @a ', ''),
      ('@', ''),
      ('al', 'al'),
      (' @Alex ', 'Alex'),
      ('sam   alex', 'sam alex'),
      ('لي', 'لي'),
      ('a_', 'a_'),
    ]) {
      expect(normalizeFriendSearch(text), query, reason: text);
    }
  });

  test('tells a request from a friendship', () async {
    rpc.answer = answers['requested'];
    expect(await repository.requestByUsername('nora'), isFalse);
    rpc.answer = {'state': 'friends'};
    expect(await repository.request('u2'), isTrue);
    expect(rpc.calls.map((c) => [c.function, c.params]), [
      [
        'request_friend_by_username',
        {'p_username': 'nora'},
      ],
      [
        'request_friend',
        {'p_user_id': 'u2'},
      ],
    ]);
  });

  test('calls the functions with the names of the database', () async {
    await repository.answerRequest('r1', accept: false);
    await repository.cancelRequest('r1');
    await repository.removeFriend('u2');
    await repository.block('u2');
    await repository.unblock('u2');
    await repository.invite(boardId: 'b1', userId: 'u2');
    await repository.declineInvite('i1');
    expect(rpc.calls.map((c) => [c.function, c.params]), [
      [
        'answer_friend_request',
        {'p_request_id': 'r1', 'p_accept': false},
      ],
      [
        'cancel_friend_request',
        {'p_request_id': 'r1'},
      ],
      [
        'remove_friend',
        {'p_user_id': 'u2'},
      ],
      [
        'block_user',
        {'p_user_id': 'u2'},
      ],
      [
        'unblock_user',
        {'p_user_id': 'u2'},
      ],
      [
        'invite_friend',
        {'p_board_id': 'b1', 'p_user_id': 'u2'},
      ],
      [
        'decline_board_invite',
        {'p_invite_id': 'i1'},
      ],
    ]);
  });

  test('a limit says how long to wait, in both languages', () async {
    rpc.fail('too_many_lookups', details: '1501');
    try {
      await repository.requestByUsername('nobody');
      fail('no error');
    } on BoardFailureException catch (error) {
      expect(error.failure, BoardFailure.tooManyLookups);
      expect(
        AppLocalizationsEn().boardFailureMessage(
          error.failure,
          retryAfter: error.retryAfter,
        ),
        'Too many names that were not found. Try again in 26 minutes.',
      );
    }
    rpc.fail('request_limit', details: '7200');
    try {
      await repository.request('u2');
      fail('no error');
    } on BoardFailureException catch (error) {
      expect(
        AppLocalizationsAr().boardFailureMessage(
          error.failure,
          retryAfter: error.retryAfter,
        ),
        'يمكنك إرسال 20 طلبًا في اليوم. حاول بعد ساعتين.',
      );
    }
  });

  test('too many searches: of a minute, or of a day', () async {
    Future<(String, String)> message(String seconds) async {
      rpc.fail('too_many_searches', details: seconds);
      try {
        await repository.search('laila');
        fail('no error');
      } on BoardFailureException catch (error) {
        expect(error.failure, BoardFailure.tooManySearches);
        String text(AppLocalizations l10n) => l10n.boardFailureMessage(
          error.failure,
          retryAfter: error.retryAfter,
        );
        return (text(AppLocalizationsEn()), text(AppLocalizationsAr()));
      }
    }

    expect(await message('40'), (
      'Too many searches. Try again in 1 minute.',
      'عمليات بحث كثيرة. حاول مرة أخرى بعد دقيقة واحدة.',
    ));
    expect(await message('14400'), (
      'Too many searches today. Try again in 4 hours.',
      'عمليات بحث كثيرة اليوم. حاول بعد 4 ساعات.',
    ));
  });

  test('every failure has a text in both languages', () {
    for (final l10n in [AppLocalizationsEn(), AppLocalizationsAr()]) {
      for (final failure in BoardFailure.values) {
        expect(l10n.boardFailureMessage(failure), isNotEmpty);
      }
    }
  });
}
