import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../boards/domain/board_failure.dart';
import '../data/progress_repository.dart';
import '../domain/progress.dart';

final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => SupabaseProgressRepository(ref.watch(supabaseClientProvider)),
);

/// The screens show an error with a retry button instead of retrying on
/// their own.
Duration? _noRetry(int retryCount, Object error) => null;

/// Level, achievements and rewards of the signed-in user; null for guests,
/// and before the account is complete.
///
/// Nobody announces that the server granted something: invalidate it when the
/// user did something that may count. It is also read again when the app comes
/// back to the foreground.
class ProgressNotifier extends AsyncNotifier<Progress?> {
  @override
  Future<Progress?> build() async {
    final userId = ref.watch(authUserIdProvider);
    final profileId = ref.watch(
      currentProfileProvider.select((profile) => profile.value?.id),
    );
    if (userId == null || profileId != userId) return null;
    final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(lifecycle.dispose);
    return ref.watch(progressRepositoryProvider).fetchProgress();
  }

  /// Wears [rewardId], or takes off what there is of [kind]. Returns what went
  /// wrong, or null.
  Future<BoardFailure?> equip(RewardKind kind, String? rewardId) => _change(
    () => ref.read(progressRepositoryProvider).equip(kind, rewardId),
    (progress) => progress.withEquipped(kind, rewardId),
  );

  /// Puts an achievement on the profile, or takes it off.
  Future<BoardFailure?> setShown(String achievementId, {required bool shown}) {
    final now = state.value?.showcase ?? const <String>[];
    final ids = [
      for (final id in now)
        if (id != achievementId) id,
      if (shown) achievementId,
    ];
    return _change(
      () => ref.read(progressRepositoryProvider).setShowcase(ids),
      (progress) => progress.withShowcase(ids),
    );
  }

  Future<BoardFailure?> _change(
    Future<void> Function() save,
    Progress Function(Progress progress) change,
  ) async {
    try {
      await save();
    } on BoardFailureException catch (error) {
      return error.failure;
    } on Object {
      return BoardFailure.unknown;
    }
    if (!ref.mounted) return null;
    if (state.value case final progress?) state = AsyncData(change(progress));
    // The frame and the title are part of it.
    ref.invalidate(currentProfileProvider);
    return null;
  }
}

final progressProvider = AsyncNotifierProvider<ProgressNotifier, Progress?>(
  ProgressNotifier.new,
  retry: _noRetry,
);

/// The profile of another member of a board.
final profileShowcaseProvider = FutureProvider.autoDispose
    .family<ProfileShowcase, String>((ref, userId) {
      ref.watch(authUserIdProvider);
      return ref.watch(progressRepositoryProvider).fetchShowcase(userId);
    }, retry: _noRetry);

/// The brushes for the drawing toolbar, also the locked ones. Empty for
/// guests, and as long as it is not known which ones are unlocked.
final brushRewardsProvider = Provider<List<Reward>>(
  (ref) =>
      ref.watch(progressProvider).value?.rewardsOf(RewardKind.brush) ??
      const [],
);
