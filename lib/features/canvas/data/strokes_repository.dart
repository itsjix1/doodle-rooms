import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/stroke.dart';

/// Most strokes one [StrokesRepository.fetchStrokes] page returns (the
/// server caps it at this too).
const int kStrokesPageSize = 1000;

/// What the server made of saved strokes, by id: when they were saved, and
/// their place in the painting order. That is the one they came with, unless it
/// was out of all proportion.
typedef SavedStrokes = ({Map<String, int> seqs, Map<String, int> paintOrders});

/// Reads the rows `save_strokes` and `save_round_strokes` return.
SavedStrokes savedStrokesFromRows(List<dynamic> rows) {
  final saved = (seqs: <String, int>{}, paintOrders: <String, int>{});
  for (final row in rows.cast<Map<dynamic, dynamic>>()) {
    final id = row['id'] as String;
    final seq = (row['seq'] as num).toInt();
    saved.seqs[id] = seq;
    saved.paintOrders[id] = parsePaintOrder(row['paint_order']) ?? seq;
  }
  return saved;
}

/// Reading and saving a board's strokes.
///
/// Every method throws [BoardFailureException] on failure.
abstract interface class StrokesRepository {
  /// Strokes with a seq greater than [afterSeq], in seq order, at most
  /// [limit] of them. A page shorter than [limit] is the last one. To paint
  /// them, put them [inPaintOrder] once all are there.
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  });

  /// Saves [strokes] (in this order). Strokes saved before (a retry) come back
  /// as they were saved then.
  Future<SavedStrokes> saveStrokes(String boardId, List<Stroke> strokes);
}

/// Every stroke of [boardId], fetched page by page, in seq order.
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
  Future<SavedStrokes> saveStrokes(String boardId, List<Stroke> strokes) =>
      _guard(
        () async => savedStrokesFromRows(
          await _client.rpc<List<dynamic>>(
            'save_strokes',
            params: {
              'p_board_id': boardId,
              'p_strokes': [for (final stroke in strokes) stroke.toJson()],
            },
          ),
        ),
      );
}
