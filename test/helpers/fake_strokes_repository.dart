import 'dart:async';

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';

/// In-memory server for strokes: ids are unique per board, saving the same
/// id again returns its existing seq, like `save_strokes`.
class FakeStrokesRepository implements StrokesRepository {
  /// Saved strokes by board id, in seq order.
  final Map<String, List<Stroke>> boards = {};
  var _nextSeq = 1;

  /// The next save calls fail with these, one per call, before storing
  /// anything.
  final List<BoardFailure> saveFailures = [];

  /// The next save calls store the strokes but then fail with these, one
  /// per call: the response was lost.
  final List<BoardFailure> lostResponses = [];

  /// When set, fetches throw it.
  BoardFailure? fetchFailure;

  /// When set, every call waits for it.
  Completer<void>? gate;

  final List<List<String>> saveCalls = [];
  final List<({int afterSeq, int limit})> fetchCalls = [];

  List<Stroke> saved(String boardId) => List.of(boards[boardId] ?? const []);

  /// Adds already saved strokes to [boardId]; returns them with their seq.
  List<Stroke> seed(String boardId, List<Stroke> strokes) {
    final list = boards.putIfAbsent(boardId, () => []);
    final added = [for (final s in strokes) s.withSeq(_nextSeq++)];
    list.addAll(added);
    return added;
  }

  @override
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) async {
    fetchCalls.add((afterSeq: afterSeq, limit: limit));
    await gate?.future;
    if (fetchFailure != null) throw BoardFailureException(fetchFailure!);
    return (boards[boardId] ?? const <Stroke>[])
        .where((s) => s.seq! > afterSeq)
        .take(limit)
        .toList();
  }

  @override
  Future<Map<String, int>> saveStrokes(
    String boardId,
    List<Stroke> strokes,
  ) async {
    saveCalls.add([for (final s in strokes) s.id]);
    await gate?.future;
    if (saveFailures.isNotEmpty) {
      throw BoardFailureException(saveFailures.removeAt(0));
    }
    final list = boards.putIfAbsent(boardId, () => []);
    final result = <String, int>{};
    for (final stroke in strokes) {
      final existing = list.where((s) => s.id == stroke.id).firstOrNull;
      if (existing != null) {
        result[stroke.id] = existing.seq!;
      } else {
        final saved = stroke.withSeq(_nextSeq++);
        list.add(saved);
        result[stroke.id] = saved.seq!;
      }
    }
    if (lostResponses.isNotEmpty) {
      throw BoardFailureException(lostResponses.removeAt(0));
    }
    return result;
  }
}

/// [DraftStore] in memory.
class MemoryDraftStore implements DraftStore {
  final Map<String, List<Stroke>> drafts = {};
  int saveCalls = 0;

  @override
  Future<List<Stroke>> load(String key) async => List.of(drafts[key] ?? []);

  @override
  Future<void> save(String key, List<Stroke> strokes) async {
    saveCalls++;
    if (strokes.isEmpty) {
      drafts.remove(key);
    } else {
      drafts[key] = List.of(strokes);
    }
  }

  @override
  Future<void> clear(String key) async => drafts.remove(key);

  @override
  Future<void> clearUser(String userId) =>
      clearOthers(draftKey(userId: userId, boardId: ''));

  @override
  Future<void> clearOthers(String prefix, {String? keep}) async =>
      drafts.removeWhere((key, _) => key.startsWith(prefix) && key != keep);
}
