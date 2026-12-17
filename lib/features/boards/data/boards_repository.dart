import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/board.dart';
import '../domain/board_failure.dart';
import 'board_error_mapper.dart';

/// Board (room) access used by the app.
///
/// Every method throws [BoardFailureException] on failure; callers never
/// see backend-specific errors.
abstract interface class BoardsRepository {
  Future<Board> createBoard({
    required BoardType type,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
  });

  /// Joins the board with [code] (normalized by the server too). Returns
  /// the board when the user is already a member.
  Future<Board> joinByCode(String code);

  /// Joins a random public board with a free seat.
  Future<Board> quickMatch();

  Future<void> leaveBoard(String boardId);

  Future<void> promoteMember({required String boardId, required String userId});

  Future<void> removeMember({required String boardId, required String userId});

  /// The current user's active boards, most recent activity first.
  Future<List<MyBoard>> myBoards();

  /// The board and its members. Fails with [BoardFailure.boardNotFound]
  /// when the board does not exist or the user is not a member.
  Future<BoardRoom> fetchRoom(String boardId);
}

class SupabaseBoardsRepository implements BoardsRepository {
  SupabaseBoardsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  Future<Board> _boardRpc(String function, [Map<String, dynamic>? params]) =>
      _guard(() async {
        final result = await _client.rpc<dynamic>(function, params: params);
        return Board.fromJson(Map<String, dynamic>.from(result as Map));
      });

  @override
  Future<Board> createBoard({
    required BoardType type,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
  }) => _boardRpc('create_board', {
    'p_type': type.name,
    'p_title': title,
    'p_max_players': maxPlayers,
    'p_visibility': visibility.name,
  });

  @override
  Future<Board> joinByCode(String code) =>
      _boardRpc('join_board_by_code', {'p_code': code});

  @override
  Future<Board> quickMatch() => _boardRpc('quick_match');

  @override
  Future<void> leaveBoard(String boardId) => _guard(
    () => _client.rpc<void>('leave_board', params: {'p_board_id': boardId}),
  );

  @override
  Future<void> promoteMember({
    required String boardId,
    required String userId,
  }) => _guard(
    () => _client.rpc<void>(
      'promote_member',
      params: {'p_board_id': boardId, 'p_user_id': userId},
    ),
  );

  @override
  Future<void> removeMember({
    required String boardId,
    required String userId,
  }) => _guard(
    () => _client.rpc<void>(
      'remove_member',
      params: {'p_board_id': boardId, 'p_user_id': userId},
    ),
  );

  @override
  Future<List<MyBoard>> myBoards() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('my_boards');
    return [
      for (final row in rows)
        MyBoard.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  });

  @override
  Future<BoardRoom> fetchRoom(String boardId) => _guard(() async {
    // Future.wait rethrows the first error as is, so it maps like any other.
    final results = await Future.wait<Object?>([
      // RLS only returns boards the user is a member of.
      _client.from('boards').select().eq('id', boardId).maybeSingle(),
      _client
          .rpc<List<dynamic>>(
            'get_board_members',
            params: {'p_board_id': boardId},
          )
          .catchError((Object error) {
            // Not a member reads as "not found", like the board itself.
            if (mapBoardError(error) == BoardFailure.notAMember) {
              return <dynamic>[];
            }
            throw error;
          }),
    ]);
    final boardRow = results[0] as Map<String, dynamic>?;
    final memberRows = results[1]! as List<dynamic>;
    if (boardRow == null || memberRows.isEmpty) {
      throw const BoardFailureException(BoardFailure.boardNotFound);
    }
    return BoardRoom(
      board: Board.fromJson(boardRow),
      members: [
        for (final row in memberRows)
          BoardMember.fromJson(Map<String, dynamic>.from(row as Map)),
      ],
    );
  });
}
