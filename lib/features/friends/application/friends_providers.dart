import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../boards/application/boards_providers.dart';
import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../data/friends_repository.dart';
import '../domain/friends.dart';

final friendsRepositoryProvider = Provider<FriendsRepository>(
  (ref) => SupabaseFriendsRepository(ref.watch(supabaseClientProvider)),
);

/// The screens show an error with a retry button instead of retrying on
/// their own.
Duration? _noRetry(int retryCount, Object error) => null;

/// Nobody is told about requests and invites: they are read again when the
/// app comes back to the foreground.
void _refreshOnResume(Ref ref) {
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
}

/// Friends, requests and blocked people. Read anew each time a screen needs
/// it.
final friendsProvider = FutureProvider.autoDispose<FriendList>((ref) async {
  if (ref.watch(authUserIdProvider) == null) return const FriendList();
  _refreshOnResume(ref);
  return ref.watch(friendsRepositoryProvider).fetchFriends();
}, retry: _noRetry);

/// The invites this user can accept.
final boardInvitesProvider = FutureProvider.autoDispose<List<BoardInvite>>((
  ref,
) async {
  if (ref.watch(authUserIdProvider) == null) return const [];
  _refreshOnResume(ref);
  return ref.watch(friendsRepositoryProvider).fetchInvites();
}, retry: _noRetry);

/// Requests and invites that wait for an answer, for the badge.
final waitingCountProvider = FutureProvider<int>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  final profileId = ref.watch(
    currentProfileProvider.select((profile) => profile.value?.id),
  );
  if (userId == null || profileId != userId) return 0;
  _refreshOnResume(ref);
  return ref.watch(friendsRepositoryProvider).countWaiting();
}, retry: _noRetry);

/// Who this user invited to a board.
final invitedToProvider = FutureProvider.autoDispose
    .family<Set<String>, String>((ref, boardId) {
      ref.watch(authUserIdProvider);
      return ref.watch(friendsRepositoryProvider).invitedTo(boardId);
    }, retry: _noRetry);

/// How something ended: with a [value], or with an [error].
typedef Outcome<T> = ({T? value, BoardFailureException? error});

/// Everything a user does with friends. The lists are read again afterwards,
/// also after an error: it often means they are out of date.
class FriendActions {
  const FriendActions(this._ref);

  final Ref _ref;

  FriendsRepository get _repository => _ref.read(friendsRepositoryProvider);

  Future<Outcome<T>> _try<T>(Future<T> Function() action) async {
    try {
      return (value: await action(), error: null);
    } on BoardFailureException catch (error) {
      return (value: null, error: error);
    } on Object catch (error) {
      return (
        value: null,
        error: BoardFailureException(BoardFailure.unknown, error),
      );
    } finally {
      _ref
        ..invalidate(friendsProvider)
        ..invalidate(boardInvitesProvider)
        ..invalidate(waitingCountProvider);
    }
  }

  /// The value is true when they are friends at once.
  Future<Outcome<bool>> requestByUsername(String username) =>
      _try(() => _repository.requestByUsername(username));

  Future<Outcome<bool>> request(String userId) =>
      _try(() => _repository.request(userId));

  Future<BoardFailureException?> answer(
    String requestId, {
    required bool accept,
  }) async =>
      (await _try(() => _repository.answerRequest(requestId, accept: accept)))
          .error;

  Future<BoardFailureException?> cancel(String requestId) async =>
      (await _try(() => _repository.cancelRequest(requestId))).error;

  Future<BoardFailureException?> remove(String userId) async =>
      (await _try(() => _repository.removeFriend(userId))).error;

  Future<BoardFailureException?> block(String userId) async =>
      (await _try(() => _repository.block(userId))).error;

  Future<BoardFailureException?> unblock(String userId) async =>
      (await _try(() => _repository.unblock(userId))).error;

  Future<Outcome<Board>> acceptInvite(String inviteId) async {
    final outcome = await _try(() => _repository.acceptInvite(inviteId));
    if (outcome.value != null) _ref.invalidate(myBoardsProvider);
    return outcome;
  }

  Future<BoardFailureException?> declineInvite(String inviteId) async =>
      (await _try(() => _repository.declineInvite(inviteId))).error;

  Future<BoardFailureException?> invite({
    required String boardId,
    required String userId,
  }) async {
    final outcome = await _try(
      () => _repository.invite(boardId: boardId, userId: userId),
    );
    _ref.invalidate(invitedToProvider(boardId));
    return outcome.error;
  }
}

final friendActionsProvider = Provider<FriendActions>(FriendActions.new);
