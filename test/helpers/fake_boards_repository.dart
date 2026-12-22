import 'dart:async';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_deletion.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';

/// In-memory [BoardsRepository] for widget tests. Acts as the user
/// [currentUserId] (the signed-in user of `FakeAuthRepository.signedIn`).
class FakeBoardsRepository implements BoardsRepository {
  FakeBoardsRepository({this.currentUserId = 'user-1'});

  final String currentUserId;

  final Map<String, Board> boards = {};
  final Map<String, List<BoardMember>> members = {};

  /// When set, the matching call throws it.
  BoardFailure? createFailure;
  BoardFailure? joinFailure;
  Duration? joinRetryAfter;
  BoardFailure? quickMatchFailure;
  BoardFailure? myBoardsFailure;
  BoardFailure? fetchRoomFailure;
  BoardFailure? leaveFailure;
  BoardFailure? memberActionFailure;

  /// When set, [myBoards] waits for it, to show the loading state.
  Completer<void>? myBoardsGate;

  /// When set, [removeMember] waits for it.
  Completer<void>? removeGate;

  /// Board [quickMatch] joins; when null it fails with noBoardAvailable.
  String? quickMatchBoardId;

  /// Finish votes by board id (user ids).
  final Map<String, Set<String>> votes = {};
  BoardFailure? voteFailure;
  final List<String> voteCalls = [];
  final List<String> cancelVoteCalls = [];
  final List<({String? afterId, int limit})> finishedCalls = [];
  int fetchRoomCalls = 0;

  /// Open deletion requests by board id.
  final Map<String, BoardDeletionRequest> deletions = {};
  final Set<String> deletedBoards = {};
  final Set<String> hiddenBoards = {};

  /// When set, asking for a deletion and answering throw it.
  BoardFailureException? deletionFailure;
  BoardFailure? hideFailure;
  final List<({String boardId, bool alone})> deletionCalls = [];
  final List<({String requestId, bool agree})> deletionVoteCalls = [];
  int fetchDeletionCalls = 0;
  var _nextRequest = 1;

  final List<
    ({BoardType type, String title, int maxPlayers, BoardVisibility visibility})
  >
  createCalls = [];

  /// How the first round is played, for each of [createCalls].
  final List<ChallengeOptions?> createdChallenges = [];
  final List<String> joinCalls = [];
  final List<String> leaveCalls = [];
  final List<String> promoteCalls = [];
  final List<String> removeCalls = [];
  int quickMatchCalls = 0;
  int myBoardsCalls = 0;

  var _nextId = 1;

  static BoardMember member(
    String userId,
    String name, {
    BoardRole role = BoardRole.member,
    int minutesAgo = 10,
  }) => BoardMember(
    userId: userId,
    role: role,
    joinedAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
    username: name.toLowerCase().replaceAll(' ', '_'),
    displayName: name,
    avatarColor: AppColors.mustard,
  );

  static final BoardMember me = member(
    'user-1',
    'سارة',
    role: BoardRole.admin,
    minutesAgo: 60,
  );

  /// Adds a board with [boardMembers] (the current user as admin by
  /// default) and returns it.
  Board addBoard({
    String? id,
    String code = 'ABC234',
    String title = 'قطط في الفضاء',
    BoardType type = BoardType.free,
    int maxPlayers = 4,
    BoardVisibility visibility = BoardVisibility.private,
    String? ownerId,
    Duration lastActivity = const Duration(minutes: 5),
    List<BoardMember>? boardMembers,
    BoardStatus status = BoardStatus.active,
    DateTime? finishedAt,
  }) {
    final boardId = id ?? 'board-${_nextId++}';
    final now = DateTime.now();
    final board = Board(
      id: boardId,
      code: code,
      type: type,
      title: title,
      maxPlayers: maxPlayers,
      visibility: visibility,
      status: status,
      ownerId: ownerId ?? currentUserId,
      lastActivityAt: now.subtract(lastActivity),
      createdAt: now.subtract(lastActivity),
      finishedAt: status == BoardStatus.active
          ? null
          : finishedAt ?? now.subtract(lastActivity),
    );
    boards[boardId] = board;
    members[boardId] = [
      ...(boardMembers ?? [me]),
    ];
    return board;
  }

  bool _isMember(String boardId) =>
      members[boardId]?.any((m) => m.userId == currentUserId) ?? false;

  Never _fail(BoardFailure failure) => throw BoardFailureException(failure);

  @override
  Future<Board> createBoard({
    required BoardType type,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
    ChallengeOptions? challenge,
  }) async {
    createdChallenges.add(challenge);
    createCalls.add((
      type: type,
      title: title,
      maxPlayers: maxPlayers,
      visibility: visibility,
    ));
    if (createFailure != null) _fail(createFailure!);
    return addBoard(
      code: 'NEWCDE2${createCalls.length + 1}',
      title: title,
      type: type,
      maxPlayers: maxPlayers,
      visibility: visibility,
      lastActivity: Duration.zero,
    );
  }

  @override
  Future<Board> joinByCode(String code) async {
    joinCalls.add(code);
    if (joinFailure != null) {
      throw BoardFailureException(joinFailure!, null, joinRetryAfter);
    }
    final board = boards.values.where((b) => b.code == code).firstOrNull;
    if (board == null) _fail(BoardFailure.boardNotFound);
    if (!_isMember(board.id)) {
      members[board.id]!.add(member(currentUserId, 'سارة', minutesAgo: 0));
    }
    return board;
  }

  @override
  Future<Board> quickMatch() async {
    quickMatchCalls++;
    if (quickMatchFailure != null) _fail(quickMatchFailure!);
    final boardId = quickMatchBoardId;
    if (boardId == null) _fail(BoardFailure.noBoardAvailable);
    members[boardId]!.add(member(currentUserId, 'سارة', minutesAgo: 0));
    return boards[boardId]!;
  }

  @override
  Future<void> leaveBoard(String boardId) async {
    leaveCalls.add(boardId);
    if (leaveFailure != null) _fail(leaveFailure!);
    removeFrom(boardId, currentUserId);
  }

  @override
  Future<void> promoteMember({
    required String boardId,
    required String userId,
  }) async {
    promoteCalls.add(userId);
    if (memberActionFailure != null) _fail(memberActionFailure!);
    final list = members[boardId]!;
    final index = list.indexWhere((m) => m.userId == userId);
    final old = list[index];
    list[index] = BoardMember(
      userId: old.userId,
      role: BoardRole.admin,
      joinedAt: old.joinedAt,
      username: old.username,
      displayName: old.displayName,
      avatarColor: old.avatarColor,
    );
  }

  @override
  Future<void> removeMember({
    required String boardId,
    required String userId,
  }) async {
    removeCalls.add(userId);
    await removeGate?.future;
    if (memberActionFailure != null) _fail(memberActionFailure!);
    removeFrom(boardId, userId);
  }

  @override
  Future<List<MyBoard>> myBoards() async {
    myBoardsCalls++;
    await myBoardsGate?.future;
    if (myBoardsFailure != null) _fail(myBoardsFailure!);
    final mine = [
      for (final board in boards.values)
        if (_isMember(board.id)) _myBoard(board),
    ]..sort((a, b) => b.board.lastActivityAt.compareTo(a.board.lastActivityAt));
    return mine;
  }

  MyBoard _myBoard(Board board) => MyBoard(
    board: board,
    role: members[board.id]!.firstWhere((m) => m.userId == currentUserId).role,
    memberCount: members[board.id]!.length,
    deletionPending: deletions.containsKey(board.id),
    deletionVoted: deletions[board.id]?.votes.contains(currentUserId) ?? false,
  );

  /// Takes a member off a board, with their votes; that may be what the
  /// others were waiting for to delete it.
  void removeFrom(String boardId, String userId) {
    members[boardId]?.removeWhere((m) => m.userId == userId);
    votes[boardId]?.remove(userId);
    if (deletions[boardId] case final request?) {
      deletions[boardId] = _with(request, {...request.votes}..remove(userId));
      _deleteIfAgreed(boardId);
    }
  }

  BoardDeletionRequest _with(BoardDeletionRequest r, Set<String> votes) =>
      BoardDeletionRequest(
        id: r.id,
        startedBy: r.startedBy,
        expiresAt: r.expiresAt,
        votes: votes,
      );

  /// [userId] asks the members to delete [boardId].
  BoardDeletionRequest askDeletion(
    String boardId,
    String userId, {
    Duration left = const Duration(days: 6, hours: 12),
  }) => deletions[boardId] = BoardDeletionRequest(
    id: 'request-${_nextRequest++}',
    startedBy: userId,
    expiresAt: DateTime.now().add(left),
    votes: {userId},
  );

  /// [userId] answers the open request of [boardId].
  void answerDeletion(String boardId, String userId, {required bool agree}) {
    final request = deletions[boardId]!;
    if (agree) {
      deletions[boardId] = _with(request, {...request.votes, userId});
      _deleteIfAgreed(boardId);
    } else {
      deletions.remove(boardId);
    }
  }

  void _deleteIfAgreed(String boardId) {
    final list = members[boardId]!;
    final yes = deletions[boardId]!.votes;
    if (list.isNotEmpty && list.every((m) => yes.contains(m.userId))) {
      eraseBoard(boardId);
    }
  }

  /// The board is gone for everyone.
  void eraseBoard(String boardId) {
    boards.remove(boardId);
    members.remove(boardId);
    votes.remove(boardId);
    deletions.remove(boardId);
    deletedBoards.add(boardId);
  }

  BoardDeletionState _deletionState(String boardId) => BoardDeletionState(
    deleted: deletedBoards.contains(boardId),
    request: deletions[boardId],
  );

  @override
  Future<BoardDeletionState> requestDeletion(
    String boardId, {
    bool alone = false,
  }) async {
    deletionCalls.add((boardId: boardId, alone: alone));
    if (deletionFailure != null) throw deletionFailure!;
    if (!_isMember(boardId)) _fail(BoardFailure.notAMember);
    if (members[boardId]!.length == 1) {
      if (!alone) _fail(BoardFailure.deletionConfirmAlone);
      eraseBoard(boardId);
    } else if (deletions.containsKey(boardId)) {
      _fail(BoardFailure.deletionPending);
    } else {
      askDeletion(boardId, currentUserId);
    }
    return _deletionState(boardId);
  }

  @override
  Future<BoardDeletionState> voteDeletion(
    String requestId, {
    required bool agree,
  }) async {
    deletionVoteCalls.add((requestId: requestId, agree: agree));
    if (deletionFailure != null) throw deletionFailure!;
    final boardId = deletions.keys
        .where((id) => deletions[id]!.id == requestId)
        .firstOrNull;
    if (boardId == null) _fail(BoardFailure.deletionNotPending);
    answerDeletion(boardId, currentUserId, agree: agree);
    return _deletionState(boardId);
  }

  @override
  Future<BoardDeletionRequest?> fetchDeletion(String boardId) async {
    fetchDeletionCalls++;
    if (!_isMember(boardId)) _fail(BoardFailure.notAMember);
    return deletions[boardId];
  }

  @override
  Future<void> hideBoard(String boardId) async {
    if (hideFailure != null) _fail(hideFailure!);
    if (boards[boardId]!.isLive()) _fail(BoardFailure.boardStillLive);
    hiddenBoards.add(boardId);
  }

  @override
  Future<void> unhideBoard(String boardId) async {
    if (hideFailure != null) _fail(hideFailure!);
    hiddenBoards.remove(boardId);
  }

  /// Marks [boardId] finished, as the last vote would, or closed with
  /// another [status].
  void finishBoard(
    String boardId, {
    DateTime? at,
    BoardStatus status = BoardStatus.finished,
  }) {
    final b = boards[boardId]!;
    boards[boardId] = Board(
      id: b.id,
      code: b.code,
      type: b.type,
      title: b.title,
      maxPlayers: b.maxPlayers,
      visibility: b.visibility,
      status: status,
      ownerId: b.ownerId,
      lastActivityAt: b.lastActivityAt,
      createdAt: b.createdAt,
      finishedAt: at ?? DateTime.now(),
    );
  }

  FinishVoteResult _voteState(String boardId) => FinishVoteResult(
    status: boards[boardId]!.status,
    voteCount: votes[boardId]?.length ?? 0,
    memberCount: members[boardId]!.length,
    voted: votes[boardId]?.contains(currentUserId) ?? false,
  );

  void _checkVotable(String boardId) {
    if (voteFailure != null) _fail(voteFailure!);
    if (!boards.containsKey(boardId) || !_isMember(boardId)) {
      _fail(BoardFailure.notAMember);
    }
    if (!boards[boardId]!.isLive()) _fail(BoardFailure.boardClosed);
  }

  @override
  Future<FinishVoteResult> voteFinish(String boardId) async {
    voteCalls.add(boardId);
    _checkVotable(boardId);
    final voters = votes.putIfAbsent(boardId, () => {})..add(currentUserId);
    if (finishVotesReachMajority(voters.length, members[boardId]!.length)) {
      finishBoard(boardId);
    }
    return _voteState(boardId);
  }

  @override
  Future<FinishVoteResult> cancelFinishVote(String boardId) async {
    cancelVoteCalls.add(boardId);
    _checkVotable(boardId);
    votes[boardId]?.remove(currentUserId);
    return _voteState(boardId);
  }

  @override
  Future<Set<String>> fetchFinishVotes(String boardId) async {
    if (!_isMember(boardId)) return {};
    return Set.of(votes[boardId] ?? const <String>{});
  }

  @override
  Future<List<MyBoard>> myFinishedBoards({
    MyBoard? after,
    int limit = 20,
  }) async {
    finishedCalls.add((afterId: after?.board.id, limit: limit));
    final finished =
        [
          for (final board in boards.values)
            if (_isMember(board.id) &&
                board.status == BoardStatus.finished &&
                !hiddenBoards.contains(board.id))
              _myBoard(board),
        ]..sort((a, b) {
          final byDate = b.board.finishedAt!.compareTo(a.board.finishedAt!);
          return byDate != 0 ? byDate : b.board.id.compareTo(a.board.id);
        });
    var start = 0;
    if (after != null) {
      start = finished.indexWhere((b) => b.board.id == after.board.id) + 1;
    }
    return finished.skip(start).take(limit).toList();
  }

  @override
  Future<BoardRoom> fetchRoom(String boardId) async {
    fetchRoomCalls++;
    if (fetchRoomFailure != null) _fail(fetchRoomFailure!);
    final board = boards[boardId];
    if (deletedBoards.contains(boardId)) _fail(BoardFailure.boardDeleted);
    if (board == null || !_isMember(boardId)) {
      _fail(BoardFailure.boardNotFound);
    }
    return BoardRoom(board: board, members: List.of(members[boardId]!));
  }
}
