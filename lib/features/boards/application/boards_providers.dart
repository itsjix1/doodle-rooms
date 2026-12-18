import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../auth/application/auth_providers.dart';
import '../data/boards_repository.dart';
import '../data/room_tips_store.dart';
import '../domain/board.dart';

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

/// The signed-in user's active boards; empty for guests, who never trigger
/// a fetch. Invalidate after creating, joining or leaving a board.
final myBoardsProvider = FutureProvider<List<MyBoard>>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  if (userId == null) return const [];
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
      final known = {for (final b in current.boards) b.board.id};
      state = AsyncData(
        FinishedBoards(
          boards: [
            ...current.boards,
            for (final b in page)
              if (!known.contains(b.board.id)) b,
          ],
          hasMore: page.length == pageSize,
        ),
      );
    } on Object {
      state = AsyncData(
        FinishedBoards(boards: current.boards, hasMore: true, moreFailed: true),
      );
    }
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
