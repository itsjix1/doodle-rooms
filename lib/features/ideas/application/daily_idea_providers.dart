import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/daily_idea_repository.dart';
import '../data/dismissed_idea_store.dart';
import '../domain/daily_idea.dart';

final dailyIdeaRepositoryProvider = Provider<DailyIdeaRepository>(
  (ref) => SupabaseDailyIdeaRepository(ref.watch(supabaseClientProvider)),
);

final dismissedIdeaStoreProvider = Provider<DismissedIdeaStore>(
  (ref) => SharedPrefsDismissedIdeaStore(),
);

/// An idea is an extra: when it does not load, the app does without it.
Duration? _noRetry(int retryCount, Object error) => null;

/// Today's idea; null for guests, before the account is complete, and when
/// there is none. Read again when the app comes back to the foreground: the
/// day may be another one.
final dailyIdeaProvider = FutureProvider<DailyIdea?>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  final profileId = ref.watch(
    currentProfileProvider.select((profile) => profile.value?.id),
  );
  if (userId == null || profileId != userId) return null;
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return ref.watch(dailyIdeaRepositoryProvider).today();
}, retry: _noRetry);

/// The day of the idea this user took off Home.
class DismissedIdeaNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final userId = ref.watch(authUserIdProvider);
    if (userId == null) return null;
    return ref.watch(dismissedIdeaStoreProvider).dismissedDay(userId);
  }

  void dismiss(DailyIdea idea) {
    final userId = ref.read(authUserIdProvider);
    if (userId == null) return;
    state = AsyncData(idea.day);
    // Not remembered: it is back when the app starts again.
    ref.read(dismissedIdeaStoreProvider).dismiss(userId, idea.day).ignore();
  }
}

final dismissedIdeaProvider =
    AsyncNotifierProvider<DismissedIdeaNotifier, String?>(
      DismissedIdeaNotifier.new,
      retry: _noRetry,
    );

/// The idea for the card on Home; null when there is nothing to show.
final homeIdeaProvider = Provider<DailyIdea?>((ref) {
  final idea = ref.watch(dailyIdeaProvider).value;
  final dismissed = ref.watch(dismissedIdeaProvider);
  // Only once it is known, or a dismissed card would show for a moment.
  if (idea == null || !(dismissed.hasValue || dismissed.hasError)) return null;
  return dismissed.value == idea.day ? null : idea;
});

/// The idea a board was opened with; it never changes.
final boardIdeaProvider = FutureProvider.autoDispose.family<DailyIdea?, String>(
  (ref, boardId) {
    ref.watch(authUserIdProvider);
    return ref.watch(dailyIdeaRepositoryProvider).ideaOfBoard(boardId);
  },
  retry: _noRetry,
);
