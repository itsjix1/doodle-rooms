import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/friends.dart';

/// Friends, blocked people and invites to boards.
///
/// Methods throw [BoardFailureException].
abstract interface class FriendsRepository {
  Future<FriendList> fetchFriends();

  /// The people whose names match [query], the best first. Nobody is told.
  Future<List<FoundUser>> search(String query);

  /// Asks the user with exactly this name. True when they are friends now:
  /// the other one had asked before.
  Future<bool> requestByUsername(String username);

  /// Asks somebody this user shares a board with.
  Future<bool> request(String userId);

  Future<void> answerRequest(String requestId, {required bool accept});

  Future<void> cancelRequest(String requestId);

  Future<void> removeFriend(String userId);

  /// Ends the friendship, the requests and the invites, both ways.
  Future<void> block(String userId);

  Future<void> unblock(String userId);

  /// How many requests and invites wait for this user.
  Future<int> countWaiting();

  /// The boards friends invited this user to, newest first.
  Future<List<BoardInvite>> fetchInvites();

  /// Joins the board of an invite.
  Future<Board> acceptInvite(String inviteId);

  Future<void> declineInvite(String inviteId);

  Future<void> invite({required String boardId, required String userId});

  /// Who this user invited to [boardId].
  Future<Set<String>> invitedTo(String boardId);
}

class SupabaseFriendsRepository implements FriendsRepository {
  SupabaseFriendsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(
    String function,
    Map<String, dynamic>? params,
    T Function(dynamic result) parse,
  ) async {
    try {
      return parse(await _client.rpc<dynamic>(function, params: params));
    } catch (error) {
      throw BoardFailureException(
        mapBoardError(error),
        error,
        boardRetryAfter(error),
      );
    }
  }

  static Map<String, dynamic> _map(dynamic json) =>
      Map<String, dynamic>.from(json as Map);

  static bool _areFriends(dynamic json) => _map(json)['state'] == 'friends';

  @override
  Future<FriendList> fetchFriends() =>
      _rpc('my_friends', null, (json) => FriendList.fromJson(_map(json)));

  @override
  Future<List<FoundUser>> search(String query) => _rpc(
    'search_users',
    {'p_query': query},
    (json) => [
      for (final row in json as List<dynamic>) FoundUser.fromJson(_map(row)),
    ],
  );

  @override
  Future<bool> requestByUsername(String username) =>
      _rpc('request_friend_by_username', {'p_username': username}, _areFriends);

  @override
  Future<bool> request(String userId) =>
      _rpc('request_friend', {'p_user_id': userId}, _areFriends);

  @override
  Future<void> answerRequest(String requestId, {required bool accept}) => _rpc(
    'answer_friend_request',
    {'p_request_id': requestId, 'p_accept': accept},
    (_) {},
  );

  @override
  Future<void> cancelRequest(String requestId) =>
      _rpc('cancel_friend_request', {'p_request_id': requestId}, (_) {});

  @override
  Future<void> removeFriend(String userId) =>
      _rpc('remove_friend', {'p_user_id': userId}, (_) {});

  @override
  Future<void> block(String userId) =>
      _rpc('block_user', {'p_user_id': userId}, (_) {});

  @override
  Future<void> unblock(String userId) =>
      _rpc('unblock_user', {'p_user_id': userId}, (_) {});

  @override
  Future<int> countWaiting() => _rpc('friend_counts', null, (json) {
    final counts = _map(json);
    return (counts['requests'] as num).toInt() +
        (counts['invites'] as num).toInt();
  });

  @override
  Future<List<BoardInvite>> fetchInvites() => _rpc(
    'my_board_invites',
    null,
    (json) => [
      for (final row in json as List<dynamic>) BoardInvite.fromJson(_map(row)),
    ],
  );

  @override
  Future<Board> acceptInvite(String inviteId) => _rpc('accept_board_invite', {
    'p_invite_id': inviteId,
  }, (json) => Board.fromJson(_map(json)));

  @override
  Future<void> declineInvite(String inviteId) =>
      _rpc('decline_board_invite', {'p_invite_id': inviteId}, (_) {});

  @override
  Future<void> invite({required String boardId, required String userId}) =>
      _rpc('invite_friend', {
        'p_board_id': boardId,
        'p_user_id': userId,
      }, (_) {});

  @override
  Future<Set<String>> invitedTo(String boardId) => _rpc('get_board_invites', {
    'p_board_id': boardId,
  }, (json) => {...(json as List<dynamic>).cast<String>()});
}
