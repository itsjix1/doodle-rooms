import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/board_item.dart';

enum ItemOrder { front, back }

/// Reading and changing the items of a scrapbook board.
///
/// Every method throws [BoardFailureException] on failure. All of them are
/// safe to repeat after a lost response.
abstract interface class BoardItemsRepository {
  /// Every item, from back to front.
  Future<List<BoardItem>> fetchItems(String boardId);

  /// Adds [item] on top of the others, or changes it, and returns it as
  /// stored. When someone else's newer change is already stored, that one
  /// comes back instead.
  Future<BoardItem> upsertItem(String boardId, BoardItem item);

  Future<BoardItem> reorderItem(String boardId, String itemId, ItemOrder to);

  Future<void> deleteItem(String boardId, String itemId);
}

class SupabaseBoardItemsRepository implements BoardItemsRepository {
  SupabaseBoardItemsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  static BoardItem _parse(Object? row) =>
      BoardItem.tryParse(row) ??
      (throw const BoardFailureException(BoardFailure.unknown));

  @override
  Future<List<BoardItem>> fetchItems(String boardId) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'get_board_items',
      params: {'p_board_id': boardId},
    );
    // Skips what this version of the app does not know.
    return [for (final row in rows) ?BoardItem.tryParse(row)];
  });

  @override
  Future<BoardItem> upsertItem(String boardId, BoardItem item) => _guard(
    () async => _parse(
      await _client.rpc<dynamic>(
        'upsert_board_item',
        params: {'p_board_id': boardId, 'p_item': item.toRpcJson()},
      ),
    ),
  );

  @override
  Future<BoardItem> reorderItem(String boardId, String itemId, ItemOrder to) =>
      _guard(
        () async => _parse(
          await _client.rpc<dynamic>(
            'reorder_board_item',
            params: {
              'p_board_id': boardId,
              'p_item_id': itemId,
              'p_to': to.name,
            },
          ),
        ),
      );

  @override
  Future<void> deleteItem(String boardId, String itemId) => _guard(
    () => _client.rpc<dynamic>(
      'delete_board_item',
      params: {'p_board_id': boardId, 'p_item_id': itemId},
    ),
  );
}
