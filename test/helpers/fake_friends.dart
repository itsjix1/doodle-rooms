import 'dart:async';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/friends/data/friends_repository.dart';
import 'package:doodle_rooms/features/friends/domain/friends.dart';

import 'fake_boards_repository.dart';

Person fakePerson(String userId, String name, {String? username}) => Person(
  userId: userId,
  username: username ?? userId,
  displayName: name,
  avatarColor: AppColors.mustard,
);

/// The friends of `user-1`, with the rules of the database that matter to the
/// app.
class FakeFriendsRepository implements FriendsRepository {
  final List<Person> friends = [];
  final List<ReceivedRequest> received = [];
  final List<SentRequest> sent = [];
  final List<BlockedUser> blocked = [];
  final List<BoardInvite> invites = [];

  /// Who can be found by their username, or on a shared board.
  final List<Person> others = [];

  /// Board ids of [invites], and the user ids this user invited by board.
  final Map<String, String> boardOfInvite = {};
  final Map<String, Set<String>> invited = {};

  /// The boards of the app; set by `pumpApp`.
  late BoardsRepository boards;

  /// Reading fails with it until it is cleared.
  BoardFailure? readFailure;

  /// The next changes fail with these, one each.
  final List<BoardFailureException> failures = [];

  /// Usernames that are found by themselves only, see [FoundUser.person].
  final Set<String> hidden = {};

  /// The texts that were searched for.
  final List<String> searches = [];

  /// The next searches fail with these, one each.
  final List<BoardFailureException> searchFailures = [];

  /// Searches for these texts wait until they are completed.
  final Map<String, Completer<void>> searchGates = {};

  /// The calls that change something.
  final List<String> changes = [];
  var _next = 1;

  void receiveRequest(Person from) =>
      received.add((id: 'request-${_next++}', from: from));

  void receiveInvite(Board board, Person from, {int memberCount = 1}) {
    final id = 'invite-${_next++}';
    boardOfInvite[id] = board.id;
    invites.add(
      BoardInvite(
        id: id,
        title: board.title,
        type: board.type,
        memberCount: memberCount,
        maxPlayers: board.maxPlayers,
        from: from,
      ),
    );
  }

  void _read() {
    if (readFailure case final failure?) throw BoardFailureException(failure);
  }

  void _change(String change) {
    changes.add(change);
    if (failures.isNotEmpty) throw failures.removeAt(0);
  }

  Never _fail(BoardFailure failure) => throw BoardFailureException(failure);

  void _forget(String userId) {
    friends.removeWhere((f) => f.userId == userId);
    received.removeWhere((r) => r.from.userId == userId);
    sent.removeWhere((r) => r.userId == userId);
    invites.removeWhere((i) => i.from.userId == userId);
  }

  @override
  Future<FriendList> fetchFriends() async {
    _read();
    return FriendList(
      friends: [...friends],
      received: [...received],
      sent: [...sent],
      blocked: [...blocked],
    );
  }

  bool _ask(Person? person) {
    if (person == null) _fail(BoardFailure.userUnavailable);
    if (friends.any((f) => f.userId == person.userId)) {
      _fail(BoardFailure.alreadyFriends);
    }
    final both = received.any((r) => r.from.userId == person.userId);
    _forget(person.userId);
    if (both) {
      friends.add(person);
    } else {
      sent.add((
        id: 'request-${_next++}',
        userId: person.userId,
        username: person.username,
      ));
    }
    return both;
  }

  Person? _find(bool Function(Person person) test) => [
    ...others,
    ...friends,
    for (final request in received) request.from,
  ].where(test).firstOrNull;

  @override
  Future<List<FoundUser>> search(String query) async {
    searches.add(query);
    await searchGates[query]?.future;
    if (searchFailures.isNotEmpty) throw searchFailures.removeAt(0);
    final text = query.toLowerCase();
    return [
      for (final person in <Person>{
        ...others,
        ...friends,
        for (final request in received) request.from,
      })
        if (person.username == text ||
            !hidden.contains(person.username) &&
                (person.username.contains(text) ||
                    person.displayName.toLowerCase().contains(text)))
          FoundUser(
            username: person.username,
            person: hidden.contains(person.username) ? null : person,
            relation: FriendList(
              friends: friends,
              received: received,
              sent: sent,
            ).relationTo(person.userId),
            requestId: received
                .where((r) => r.from.userId == person.userId)
                .firstOrNull
                ?.id,
          ),
    ];
  }

  @override
  Future<bool> requestByUsername(String username) async {
    _change('ask @$username');
    return _ask(_find((p) => p.username == username));
  }

  @override
  Future<bool> request(String userId) async {
    _change('ask $userId');
    return _ask(_find((p) => p.userId == userId));
  }

  @override
  Future<void> answerRequest(String requestId, {required bool accept}) async {
    _change('answer $requestId $accept');
    final request = received.where((r) => r.id == requestId).firstOrNull;
    if (request == null) _fail(BoardFailure.requestNotFound);
    received.remove(request);
    if (accept) friends.add(request.from);
  }

  @override
  Future<void> cancelRequest(String requestId) async {
    _change('cancel $requestId');
    sent.removeWhere((r) => r.id == requestId);
  }

  @override
  Future<void> removeFriend(String userId) async {
    _change('remove $userId');
    friends.removeWhere((f) => f.userId == userId);
  }

  @override
  Future<void> block(String userId) async {
    _change('block $userId');
    final person = _find((p) => p.userId == userId);
    if (person == null) _fail(BoardFailure.userUnavailable);
    _forget(userId);
    blocked.add((
      userId: userId,
      username: person.username,
      displayName: person.displayName,
    ));
  }

  @override
  Future<void> unblock(String userId) async {
    _change('unblock $userId');
    blocked.removeWhere((b) => b.userId == userId);
  }

  @override
  Future<int> countWaiting() async {
    _read();
    return received.length + invites.length;
  }

  @override
  Future<List<BoardInvite>> fetchInvites() async {
    _read();
    return [...invites];
  }

  @override
  Future<Board> acceptInvite(String inviteId) async {
    _change('join $inviteId');
    final board =
        (boards as FakeBoardsRepository).boards[boardOfInvite[inviteId]]!;
    invites.removeWhere((i) => i.id == inviteId);
    return boards.joinByCode(board.code);
  }

  @override
  Future<void> declineInvite(String inviteId) async {
    _change('decline $inviteId');
    invites.removeWhere((i) => i.id == inviteId);
  }

  @override
  Future<void> invite({required String boardId, required String userId}) async {
    _change('invite $userId');
    invited.putIfAbsent(boardId, () => {}).add(userId);
  }

  @override
  Future<Set<String>> invitedTo(String boardId) async {
    _read();
    return {...?invited[boardId]};
  }
}
