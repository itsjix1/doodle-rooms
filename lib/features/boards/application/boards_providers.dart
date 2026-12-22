import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../auth/application/auth_providers.dart';
import '../data/boards_repository.dart';
import '../data/room_tips_store.dart';
import '../domain/board.dart';
import '../domain/board_deletion.dart';

final boardsRepositoryProvider = Provider<BoardsRepository>(
  (ref) => SupabaseBoardsRepository(ref.watch(supabaseClientProvider)),
);

/// Whether each user has seen the first-time room tips.
final roomTipsStoreProvider = Provider<RoomTipsStore>(
  (ref) => SharedPrefsRoomTipsStore(),
);

/// The screens show an error with a retry button instead of retrying on
/// their own.
Duration? _noRetry(int retryCount, Object error) => null;

/// Reads a list again when the app comes back to the foreground: the others
/// may have asked to delete a board, or deleted it.
void _refreshOnResume(Ref ref) {
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
}

/// The signed-in user's active boards; empty for guests, who never trigger
/// a fetch. Invalidate after creating, joining or leaving a board.
final myBoardsProvider = FutureProvider<List<MyBoard>>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  if (userId == null) return const [];
  _refreshOnResume(ref);
  return ref.watch(boardsRepositoryProvider).myBoards();
}, retry: _noRetry);

/// A board and its members, for the room screen.
final boardRoomProvider = FutureProvider.autoDispose.family<BoardRoom, String>((
  ref,
  boardId,
) {
  // Refetch for whoever is signed in now.
  ref.watch(authUserIdProvider);
  return ref.watch(boardsRepositoryProvider).fetchRoom(boardId);
}, retry: _noRetry);

/// User ids of the members who voted to finish a board. Invalidate when a
/// vote changes (here or announced on the live channel).
final finishVotesProvider = FutureProvider.autoDispose
    .family<Set<String>, String>((ref, boardId) {
      ref.watch(authUserIdProvider);
      return ref.watch(boardsRepositoryProvider).fetchFinishVotes(boardId);
    }, retry: _noRetry);

/// The open request to delete a board for everyone, or null. Invalidate when
/// a vote changes; the room also asks again from time to time.
final boardDeletionProvider = FutureProvider.autoDispose
    .family<BoardDeletionRequest?, String>((ref, boardId) {
      ref.watch(authUserIdProvider);
      return ref.watch(boardsRepositoryProvider).fetchDeletion(boardId);
    }, retry: _noRetry);

/// The finished boards loaded so far, newest first.
class FinishedBoards {
  const FinishedBoards({
    required this.boards,
    required this.hasMore,
    this.loadingMore = false,
    this.moreFailed = false,
  });

  final List<MyBoard> boards;
  final bool hasMore;
  final bool loadingMore;

  /// Loading the next page failed; [FinishedBoardsNotifier.loadMore] tries
  /// again.
  final bool moreFailed;

  FinishedBoards _withBoards(List<MyBoard> boards) => FinishedBoards(
    boards: boards,
    hasMore: hasMore,
    loadingMore: loadingMore,
    moreFailed: moreFailed,
  );
}

/// The signed-in user's finished boards, a page at a time. Invalidate
/// when a board finishes.
class FinishedBoardsNotifier extends AsyncNotifier<FinishedBoards> {
  static const int pageSize = 20;

  @override
  Future<FinishedBoards> build() async {
    final userId = ref.watch(authUserIdProvider);
    if (userId == null) {
      return const FinishedBoards(boards: [], hasMore: false);
    }
    _refreshOnResume(ref);
    final page = await ref
        .watch(boardsRepositoryProvider)
        .myFinishedBoards(limit: pageSize);
    return FinishedBoards(boards: page, hasMore: page.length == pageSize);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      FinishedBoards(boards: current.boards, hasMore: true, loadingMore: true),
    );
    try {
      final page = await ref
          .read(boardsRepositoryProvider)
          .myFinishedBoards(after: current.boards.last, limit: pageSize);
      // One may have been taken off the list in the meantime.
      final boards = state.value?.boards ?? current.boards;
      final known = {for (final b in boards) b.board.id};
      state = AsyncData(
        FinishedBoards(
          boards: [
            ...boards,
            for (final b in page)
              if (!known.contains(b.board.id)) b,
          ],
          hasMore: page.length == pageSize,
        ),
      );
    } on Object {
      state = AsyncData(
        FinishedBoards(
          boards: state.value?.boards ?? current.boards,
          hasMore: true,
          moreFailed: true,
        ),
      );
    }
  }

  /// Takes [board] off this user's list.
  Future<void> hide(MyBoard board) async {
    await ref.read(boardsRepositoryProvider).hideBoard(board.board.id);
    final current = state.value;
    if (current == null) return;
    final left = [
      for (final b in current.boards)
        if (b.board.id != board.board.id) b,
    ];
    state = AsyncData(current._withBoards(left));
    // There may be older ones that were never loaded.
    if (left.isEmpty && current.hasMore) ref.invalidateSelf();
  }

  /// Puts [board] back where it was.
  Future<void> unhide(MyBoard board) async {
    await ref.read(boardsRepositoryProvider).unhideBoard(board.board.id);
    final current = state.value;
    if (current == null) return;
    final boards = [
      for (final b in current.boards)
        if (b.board.id != board.board.id) b,
    ];
    final finishedAt = board.board.finishedAt;
    var index = finishedAt == null
        ? 0
        : boards.indexWhere(
            (b) => b.board.finishedAt?.isBefore(finishedAt) ?? false,
          );
    if (index < 0) {
      if (current.hasMore) {
        // It may belong to a page that is not loaded. As the last of the list
        // it would make the next page start too late.
        ref.invalidateSelf();
        return;
      }
      index = boards.length;
    }
    state = AsyncData(current._withBoards(boards..insert(index, board)));
  }
}

final finishedBoardsProvider =
    AsyncNotifierProvider<FinishedBoardsNotifier, FinishedBoards>(
      FinishedBoardsNotifier.new,
      retry: _noRetry,
    );

/// Opens the system share sheet. Replaced in tests.
typedef ShareText = Future<void> Function(String text);

final shareTextProvider = Provider<ShareText>(
  (ref) =>
      (text) => SharePlus.instance.share(ShareParams(text: text)),
);
