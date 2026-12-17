import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../auth/application/auth_providers.dart';
import '../data/boards_repository.dart';
import '../domain/board.dart';

final boardsRepositoryProvider = Provider<BoardsRepository>(
  (ref) => SupabaseBoardsRepository(ref.watch(supabaseClientProvider)),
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

/// Opens the system share sheet. Replaced in tests.
typedef ShareText = Future<void> Function(String text);

final shareTextProvider = Provider<ShareText>(
  (ref) =>
      (text) => SharePlus.instance.share(ShareParams(text: text)),
);
