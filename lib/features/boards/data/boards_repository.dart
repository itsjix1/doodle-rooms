import 'package:supabase_flutter/supabase_flutter.dart';

import '../../challenge/domain/challenge.dart';
import '../domain/board.dart';
import '../domain/board_deletion.dart';
import '../domain/board_failure.dart';
import 'board_error_mapper.dart';

/// Board (room) access used by the app.
///
/// Every method throws [BoardFailureException] on failure; callers never
/// see backend-specific errors.
abstract interface class BoardsRepository {
  /// [challenge] sets up the first round of a challenge board.
  Future<Board> createBoard({
    required BoardType type,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
    ChallengeOptions? challenge,
  });

  /// Joins the board with [code] (normalized by the server too). Returns
  /// the board when the user is already a member. After too many failed
  /// codes it fails with [BoardFailure.tooManyAttempts] for a while.
  Future<Board> joinByCode(String code);

  /// Joins a random public board with a free seat.
  Future<Board> quickMatch();

  Future<void> leaveBoard(String boardId);

  Future<void> promoteMember({required String boardId, required String userId});

  Future<void> removeMember({required String boardId, required String userId});

  /// The current user's active boards, most recent activity first.
  Future<List<MyBoard>> myBoards();

  /// The board and its members. Fails with [BoardFailure.boardNotFound]
  /// when the board does not exist or the user is not a member, and with
  /// [BoardFailure.boardDeleted] when its members deleted it.
  Future<BoardRoom> fetchRoom(String boardId);

  /// Votes to finish [boardId]; the board finishes when the votes are a
  /// majority of its members. Voting twice changes nothing.
  Future<FinishVoteResult> voteFinish(String boardId);

  /// Takes the user's finish vote back.
  Future<FinishVoteResult> cancelFinishVote(String boardId);

  /// User ids of the members who voted to finish [boardId].
  Future<Set<String>> fetchFinishVotes(String boardId);

  /// The user's finished boards, newest first, [limit] per page. Pass the
  /// last board of a page as [after] for the next one.
  Future<List<MyBoard>> myFinishedBoards({MyBoard? after, int limit = 20});

  /// Takes a board that is over off this user's list. Nothing changes for the
  /// other members.
  Future<void> hideBoard(String boardId);

  Future<void> unhideBoard(String boardId);

  /// Asks all members to delete [boardId]; the user has said yes with it.
  ///
  /// The only member of a board deletes it at once, but has to say so with
  /// [alone]: otherwise this fails with [BoardFailure.deletionConfirmAlone].
  Future<BoardDeletionState> requestDeletion(
    String boardId, {
    bool alone = false,
  });

  /// Answers a request. A no cancels it; the last yes deletes the board.
  Future<BoardDeletionState> voteDeletion(
    String requestId, {
    required bool agree,
  });

  /// The open request to delete [boardId], if there is one.
  Future<BoardDeletionRequest?> fetchDeletion(String boardId);
}

class SupabaseBoardsRepository implements BoardsRepository {
  SupabaseBoardsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(
        mapBoardError(error),
        error,
        boardRetryAfter(error),
      );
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
    ChallengeOptions? challenge,
  }) => _boardRpc('create_board', {
    'p_type': type.name,
    'p_title': title,
    'p_max_players': maxPlayers,
    'p_visibility': visibility.name,
    if (challenge != null) ...{
      'p_challenge_mode': challenge.mode.name,
      'p_challenge_minutes': challenge.minutes,
    },
  });

  @override
  Future<Board> joinByCode(String code) =>
      _boardRpc('join_board_by_code', {'p_code': code});

  @override
  Future<Board> quickMatch() =>
      // Older apps do not say this, and are never matched with a challenge.
      _boardRpc('quick_match', {'p_challenges': true});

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

  Future<FinishVoteResult> _voteRpc(String function, String boardId) =>
      _guard(() async {
        final rows = await _client.rpc<List<dynamic>>(
          function,
          params: {'p_board_id': boardId},
        );
        if (rows.isEmpty) {
          throw const BoardFailureException(BoardFailure.boardNotFound);
        }
        return FinishVoteResult.fromJson(
          Map<String, dynamic>.from(rows.first as Map),
        );
      });

  @override
  Future<FinishVoteResult> voteFinish(String boardId) =>
      _voteRpc('vote_finish', boardId);

  @override
  Future<FinishVoteResult> cancelFinishVote(String boardId) =>
      _voteRpc('cancel_finish_vote', boardId);

  @override
  Future<Set<String>> fetchFinishVotes(String boardId) => _guard(() async {
    // RLS returns the votes of the user's own boards only.
    final rows = await _client
        .from('board_finish_votes')
        .select('user_id')
        .eq('board_id', boardId);
    return {for (final row in rows) row['user_id'] as String};
  });

  @override
  Future<List<MyBoard>> myFinishedBoards({MyBoard? after, int limit = 20}) =>
      _guard(() async {
        final rows = await _client.rpc<List<dynamic>>(
          'my_finished_boards',
          params: {
            'p_limit': limit,
            if (after?.board.finishedAt case final finishedAt?)
              'p_before_finished_at': finishedAt.toUtc().toIso8601String(),
            if (after != null) 'p_before_id': after.board.id,
          },
        );
        return [
          for (final row in rows)
            MyBoard.fromJson(Map<String, dynamic>.from(row as Map)),
        ];
      });

  @override
  Future<void> hideBoard(String boardId) => _guard(
    () => _client.rpc<void>('hide_board', params: {'p_board_id': boardId}),
  );

  @override
  Future<void> unhideBoard(String boardId) => _guard(
    () => _client.rpc<void>('unhide_board', params: {'p_board_id': boardId}),
  );

  Future<BoardDeletionState> _deletionRpc(
    String function,
    Map<String, dynamic> params,
  ) => _guard(() async {
    final result = await _client.rpc<dynamic>(function, params: params);
    return BoardDeletionState.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  });

  @override
  Future<BoardDeletionState> requestDeletion(
    String boardId, {
    bool alone = false,
  }) => _deletionRpc('request_board_deletion', {
    'p_board_id': boardId,
    'p_alone': alone,
  });

  @override
  Future<BoardDeletionState> voteDeletion(
    String requestId, {
    required bool agree,
  }) => _deletionRpc('vote_board_deletion', {
    'p_request_id': requestId,
    'p_agree': agree,
  });

  @override
  Future<BoardDeletionRequest?> fetchDeletion(String boardId) async =>
      (await _deletionRpc('get_board_deletion', {
        'p_board_id': boardId,
      })).request;

  /// Whether the members deleted [boardId]. Only tells why it is gone, so not
  /// knowing is no error.
  Future<bool> _wasDeleted(String boardId) async {
    try {
      final deletedAt = await _client.rpc<dynamic>(
        'board_deleted_at',
        params: {'p_board_id': boardId},
      );
      return deletedAt != null;
    } on Object {
      return false;
    }
  }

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
      throw BoardFailureException(
        await _wasDeleted(boardId)
            ? BoardFailure.boardDeleted
            : BoardFailure.boardNotFound,
      );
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
