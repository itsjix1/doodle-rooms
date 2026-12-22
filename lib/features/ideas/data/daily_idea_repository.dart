import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/daily_idea.dart';

/// The idea of the day, chosen by the server.
///
/// Methods throw [BoardFailureException].
abstract interface class DailyIdeaRepository {
  /// Today's idea; null when there is none.
  Future<DailyIdea?> today();

  /// Opens a free board with [idea], which can be yesterday's.
  Future<Board> createBoard({
    required DailyIdea idea,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
  });

  /// The idea [boardId] was opened with, if any.
  Future<DailyIdea?> ideaOfBoard(String boardId);
}

class SupabaseDailyIdeaRepository implements DailyIdeaRepository {
  SupabaseDailyIdeaRepository(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>?> _rpc(
    String function, [
    Map<String, dynamic>? params,
  ]) async {
    try {
      final result = await _client.rpc<dynamic>(function, params: params);
      return result == null ? null : Map<String, dynamic>.from(result as Map);
    } catch (error) {
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  static DailyIdea? _idea(Map<String, dynamic>? json) =>
      json == null ? null : DailyIdea.fromJson(json);

  @override
  Future<DailyIdea?> today() async => _idea(await _rpc('get_daily_idea'));

  @override
  Future<Board> createBoard({
    required DailyIdea idea,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
  }) async => Board.fromJson(
    (await _rpc('create_idea_board', {
      'p_day': idea.day,
      'p_title': title,
      'p_max_players': maxPlayers,
      'p_visibility': visibility.name,
    }))!,
  );

  @override
  Future<DailyIdea?> ideaOfBoard(String boardId) async =>
      _idea(await _rpc('get_board_idea', {'p_board_id': boardId}));
}
