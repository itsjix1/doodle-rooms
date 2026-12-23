import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/friends.dart';
import 'friends_providers.dart';

/// How long typing has to pause before the text is searched for.
const Duration kFriendSearchPause = Duration(milliseconds: 350);

@immutable
class FriendSearchState {
  const FriendSearchState({
    this.query = '',
    this.results,
    this.loading = false,
    this.error,
  });

  /// What is searched for; empty when there is nothing to search for.
  final String query;

  /// The last answer; null before the first one. While [loading], and after too
  /// many searches, it can be that of an earlier text.
  final List<FoundUser>? results;
  final bool loading;
  final BoardFailureException? error;

  bool get isActive => query.isNotEmpty;
}

/// The search on the friends screen. It only reads: a request is sent by
/// `FriendActions`.
class FriendSearch extends Notifier<FriendSearchState> {
  Timer? _pause;

  /// Counts the searches. An answer that is not that of the last one is late,
  /// and dropped.
  int _last = 0;

  @override
  FriendSearchState build() {
    // Another user starts anew.
    ref
      ..watch(authUserIdProvider)
      ..onDispose(() {
        _pause?.cancel();
        _last++;
      });
    return const FriendSearchState();
  }

  /// Searches for [text] once typing pauses.
  void type(String text) {
    final query = normalizeFriendSearch(text);
    if (query == state.query) return;
    _pause?.cancel();
    _last++;
    if (query.isEmpty) {
      state = const FriendSearchState();
      return;
    }
    state = FriendSearchState(
      query: query,
      results: state.results,
      loading: true,
    );
    _pause = Timer(kFriendSearchPause, searchNow);
  }

  /// Searches for the text at once, also once more.
  Future<void> searchNow() async {
    _pause?.cancel();
    final query = state.query;
    if (query.isEmpty) return;
    final search = ++_last;
    final before = state.results;
    state = FriendSearchState(query: query, results: before, loading: true);
    try {
      final results = await ref.read(friendsRepositoryProvider).search(query);
      if (search != _last) return;
      state = FriendSearchState(query: query, results: results);
    } on Object catch (error) {
      if (search != _last) return;
      final failure = error is BoardFailureException
          ? error
          : BoardFailureException(BoardFailure.unknown, error);
      state = FriendSearchState(
        query: query,
        results: failure.failure == BoardFailure.tooManySearches
            ? before
            : null,
        error: failure,
      );
    }
  }

  /// Shows on their row what somebody is to this user now.
  void mark(String username, Relation relation) {
    // An answer on its way may be from before the change.
    final late = state.loading && !(_pause?.isActive ?? false);
    state = FriendSearchState(
      query: state.query,
      results: [
        for (final user in state.results ?? const <FoundUser>[])
          user.username == username ? user.withRelation(relation) : user,
      ],
      loading: state.loading,
      error: state.error,
    );
    if (late) searchNow().ignore();
  }
}

final friendSearchProvider =
    NotifierProvider.autoDispose<FriendSearch, FriendSearchState>(
      FriendSearch.new,
    );
