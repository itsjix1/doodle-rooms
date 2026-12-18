import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/stroke.dart';

/// Most strokes one [StrokesRepository.fetchStrokes] page returns (the
/// server caps it at this too).
const int kStrokesPageSize = 1000;

/// Reading and saving a board's strokes.
///
/// Every method throws [BoardFailureException] on failure.
abstract interface class StrokesRepository {
  /// Strokes with a seq greater than [afterSeq], in seq order, at most
  /// [limit] of them. A page shorter than [limit] is the last one.
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  });

  /// Saves [strokes] (in this order) and returns the seq of each, by id.
  /// Strokes saved before (a retry) come back with their existing seq.
  Future<Map<String, int>> saveStrokes(String boardId, List<Stroke> strokes);
}

/// Every stroke of [boardId], fetched page by page.
Future<List<Stroke>> fetchAllStrokes(
  StrokesRepository repository,
  String boardId, {
  int pageSize = kStrokesPageSize,
}) async {
  final strokes = <Stroke>[];
  var afterSeq = 0;
  while (true) {
    final page = await repository.fetchStrokes(
      boardId,
      afterSeq: afterSeq,
      limit: pageSize,
    );
    strokes.addAll(page);
    if (page.length < pageSize) return strokes;
    afterSeq = page.last.seq!;
  }
}

class SupabaseStrokesRepository implements StrokesRepository {
  SupabaseStrokesRepository(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  @override
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'get_board_strokes',
      params: {
        'p_board_id': boardId,
        'p_after_seq': afterSeq,
        'p_limit': limit,
      },
    );
    return [
      for (final row in rows)
        Stroke.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  });

  @override
  Future<Map<String, int>> saveStrokes(String boardId, List<Stroke> strokes) =>
      _guard(() async {
        final rows = await _client.rpc<List<dynamic>>(
          'save_strokes',
          params: {
            'p_board_id': boardId,
            'p_strokes': [for (final stroke in strokes) stroke.toJson()],
          },
        );
        return {
          for (final row in rows.cast<Map<dynamic, dynamic>>())
            row['id'] as String: (row['seq'] as num).toInt(),
        };
      });
}
