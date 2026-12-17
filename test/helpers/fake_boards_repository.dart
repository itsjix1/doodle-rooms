import 'dart:async';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';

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
  BoardFailure? quickMatchFailure;
  BoardFailure? myBoardsFailure;
  BoardFailure? fetchRoomFailure;
  BoardFailure? leaveFailure;
  BoardFailure? memberActionFailure;

  /// When set, [myBoards] waits for it, to show the loading state.
  Completer<void>? myBoardsGate;

  /// Board [quickMatch] joins; when null it fails with noBoardAvailable.
  String? quickMatchBoardId;

  final List<
    ({BoardType type, String title, int maxPlayers, BoardVisibility visibility})
  >
  createCalls = [];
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
      status: BoardStatus.active,
      ownerId: ownerId ?? currentUserId,
      lastActivityAt: now.subtract(lastActivity),
      createdAt: now.subtract(lastActivity),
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
  }) async {
    createCalls.add((
      type: type,
      title: title,
      maxPlayers: maxPlayers,
      visibility: visibility,
    ));
    if (createFailure != null) _fail(createFailure!);
    return addBoard(
      code: 'NEW${createCalls.length}AB'.substring(0, 6),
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
    if (joinFailure != null) _fail(joinFailure!);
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
    members[boardId]?.removeWhere((m) => m.userId == currentUserId);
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
    if (memberActionFailure != null) _fail(memberActionFailure!);
    members[boardId]!.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<List<MyBoard>> myBoards() async {
    myBoardsCalls++;
    await myBoardsGate?.future;
    if (myBoardsFailure != null) _fail(myBoardsFailure!);
    final mine = [
      for (final board in boards.values)
        if (_isMember(board.id))
          MyBoard(
            board: board,
            role: members[board.id]!
                .firstWhere((m) => m.userId == currentUserId)
                .role,
            memberCount: members[board.id]!.length,
          ),
    ]..sort((a, b) => b.board.lastActivityAt.compareTo(a.board.lastActivityAt));
    return mine;
  }

  @override
  Future<BoardRoom> fetchRoom(String boardId) async {
    if (fetchRoomFailure != null) _fail(fetchRoomFailure!);
    final board = boards[boardId];
    if (board == null || !_isMember(boardId)) {
      _fail(BoardFailure.boardNotFound);
    }
    return BoardRoom(board: board, members: List.of(members[boardId]!));
  }
}
