import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/data/strokes_repository.dart';
import '../../canvas/domain/stroke.dart';
import '../domain/challenge.dart';

/// A saved stroke of a round. [drawingId] says whose drawing it is part of
/// in a versus round; it is null in a team round.
typedef RoundStroke = ({Stroke stroke, String? drawingId});

/// The rounds of challenge boards. The server decides everything: every
/// change returns the state after it, and repeating a change that was
/// already made (after a lost answer) changes nothing.
///
/// Every method throws [BoardFailureException] on failure.
abstract interface class ChallengeRepository {
  /// The board's current round.
  Future<ChallengeSnapshot> fetchState(String boardId);

  /// Every round that was drawn, first one first.
  Future<List<ChallengeRound>> fetchHistory(String boardId);

  /// Adds an idea: the member's own ([ownText]), or a random card, of [mood]
  /// when given. The new idea gets [candidateId], a UUID made here.
  Future<ChallengeSnapshot> addCandidate(
    String roundId, {
    required String candidateId,
    PromptMood? mood,
    String? ownText,
  });

  /// Votes for an idea, instead of the one voted for before.
  Future<ChallengeSnapshot> vote(String roundId, String candidateId);

  /// The round starts when every member is ready.
  Future<ChallengeSnapshot> setReady(String roundId, {required bool ready});

  /// Admins only, before the round starts.
  Future<ChallengeSnapshot> setOptions(
    String roundId,
    ChallengeOptions options,
  );

  /// Admins only.
  Future<ChallengeSnapshot> start(String roundId);

  Future<ChallengeSnapshot> voteExtension(String roundId);

  /// Ends the drawing, once the time is over.
  Future<ChallengeSnapshot> reveal(String roundId);

  Future<ChallengeSnapshot> giveBadge(
    String roundId, {
    required String drawingId,
    required ChallengeBadge badge,
  });

  /// Opens the round after [afterNumber]. Admins only.
  Future<ChallengeSnapshot> nextRound(
    String boardId, {
    required int afterNumber,
    required ChallengeOptions options,
  });

  /// Strokes of a round with a seq greater than [afterSeq], like
  /// [StrokesRepository.fetchStrokes]. While a versus round is drawn, the
  /// server only returns the user's own.
  Future<List<RoundStroke>> fetchRoundStrokes(
    String roundId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  });

  /// Like [StrokesRepository.saveStrokes], until shortly after the end of the
  /// round.
  Future<Map<String, int>> saveRoundStrokes(
    String roundId,
    List<Stroke> strokes,
  );
}

/// The strokes of one round, for a canvas.
class RoundStrokes implements StrokesRepository {
  RoundStrokes(this._repository, this.roundId);

  final ChallengeRepository _repository;
  final String roundId;

  @override
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) async => [
    for (final (:stroke, drawingId: _) in await _repository.fetchRoundStrokes(
      roundId,
      afterSeq: afterSeq,
      limit: limit,
    ))
      stroke,
  ];

  @override
  Future<Map<String, int>> saveStrokes(String boardId, List<Stroke> strokes) =>
      _repository.saveRoundStrokes(roundId, strokes);
}

class SupabaseChallengeRepository implements ChallengeRepository {
  SupabaseChallengeRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String function, Map<String, dynamic> params) async {
    try {
      return await _client.rpc<T>(function, params: params);
    } catch (error) {
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  Future<ChallengeSnapshot> _state(
    String function,
    Map<String, dynamic> params,
  ) async => ChallengeSnapshot.fromJson(
    Map<String, dynamic>.from(await _rpc<dynamic>(function, params) as Map),
  );

  @override
  Future<ChallengeSnapshot> fetchState(String boardId) =>
      _state('get_challenge_state', {'p_board_id': boardId});

  @override
  Future<List<ChallengeRound>> fetchHistory(String boardId) async {
    final rounds = await _rpc<List<dynamic>>('get_challenge_history', {
      'p_board_id': boardId,
    });
    return [
      for (final round in rounds)
        ChallengeRound.fromJson(Map<String, dynamic>.from(round as Map)),
    ];
  }

  @override
  Future<ChallengeSnapshot> addCandidate(
    String roundId, {
    required String candidateId,
    PromptMood? mood,
    String? ownText,
  }) => _state('add_challenge_candidate', {
    'p_round_id': roundId,
    'p_candidate_id': candidateId,
    'p_mood': mood?.name,
    'p_own_text': ownText,
  });

  @override
  Future<ChallengeSnapshot> vote(String roundId, String candidateId) => _state(
    'vote_challenge_candidate',
    {'p_round_id': roundId, 'p_candidate_id': candidateId},
  );

  @override
  Future<ChallengeSnapshot> setReady(String roundId, {required bool ready}) =>
      _state('set_challenge_ready', {'p_round_id': roundId, 'p_ready': ready});

  @override
  Future<ChallengeSnapshot> setOptions(
    String roundId,
    ChallengeOptions options,
  ) => _state('set_challenge_options', {
    'p_round_id': roundId,
    'p_mode': options.mode.name,
    'p_minutes': options.minutes,
  });

  @override
  Future<ChallengeSnapshot> start(String roundId) =>
      _state('start_challenge_round', {'p_round_id': roundId});

  @override
  Future<ChallengeSnapshot> voteExtension(String roundId) =>
      _state('vote_challenge_extension', {'p_round_id': roundId});

  @override
  Future<ChallengeSnapshot> reveal(String roundId) =>
      _state('reveal_challenge_round', {'p_round_id': roundId});

  @override
  Future<ChallengeSnapshot> giveBadge(
    String roundId, {
    required String drawingId,
    required ChallengeBadge badge,
  }) => _state('give_challenge_badge', {
    'p_round_id': roundId,
    'p_drawing_id': drawingId,
    'p_badge': badge.name,
  });

  @override
  Future<ChallengeSnapshot> nextRound(
    String boardId, {
    required int afterNumber,
    required ChallengeOptions options,
  }) => _state('next_challenge_round', {
    'p_board_id': boardId,
    'p_after_number': afterNumber,
    'p_mode': options.mode.name,
    'p_minutes': options.minutes,
  });

  @override
  Future<List<RoundStroke>> fetchRoundStrokes(
    String roundId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) async {
    final rows = await _rpc<List<dynamic>>('get_round_strokes', {
      'p_round_id': roundId,
      'p_after_seq': afterSeq,
      'p_limit': limit,
    });
    return [
      for (final row in rows.cast<Map<dynamic, dynamic>>())
        (
          stroke: Stroke.fromJson(Map<String, dynamic>.from(row)),
          drawingId: row['drawing_id'] as String?,
        ),
    ];
  }

  @override
  Future<Map<String, int>> saveRoundStrokes(
    String roundId,
    List<Stroke> strokes,
  ) async {
    final rows = await _rpc<List<dynamic>>('save_round_strokes', {
      'p_round_id': roundId,
      'p_strokes': [for (final stroke in strokes) stroke.toJson()],
    });
    return {
      for (final row in rows.cast<Map<dynamic, dynamic>>())
        row['id'] as String: (row['seq'] as num).toInt(),
    };
  }
}
