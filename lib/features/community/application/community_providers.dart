import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/application/auth_providers.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/domain/stroke.dart';
import '../../progress/application/progress_providers.dart';
import '../../scrapbook/data/media_cache.dart';
import '../data/community_repository.dart';
import '../data/post_thumbnails.dart';
import '../domain/post.dart';
import '../domain/weekly_event.dart';

final communityRepositoryProvider = Provider<CommunityRepository>(
  (ref) => SupabaseCommunityRepository(ref.watch(supabaseClientProvider)),
);

/// Pictures of posts on this device. Removed when signing out.
final thumbnailCacheProvider = Provider<MediaCache>(
  (ref) => FileMediaCache(
    folder: 'community_thumbnails',
    maxBytes: 40 * 1024 * 1024,
  ),
);

final postThumbnailsProvider = Provider<PostThumbnails>(
  (ref) => PostThumbnails(
    loadStrokes: ref.watch(communityRepositoryProvider).postStrokes,
    cache: ref.watch(thumbnailCacheProvider),
  ),
);

/// Opens a page of the website in the browser; false when that failed.
/// Replaced in tests.
typedef OpenLink = Future<bool> Function(Uri url);

final openLinkProvider = Provider<OpenLink>(
  (ref) => (url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  },
);

/// The screens show an error with a retry button instead of retrying on
/// their own.
Duration? _noRetry(int retryCount, Object error) => null;

/// The latest known state of every post that was loaded, by id. The lists
/// below only hold ids, so a reaction or a withdrawal shows everywhere.
class PostBook extends Notifier<Map<String, Post>> {
  @override
  Map<String, Post> build() {
    // Reactions and credits are those of the user who is signed in.
    ref.watch(authUserIdProvider);
    return const {};
  }

  void addAll(Iterable<Post> posts) =>
      state = {...state, for (final post in posts) post.id: post};

  void change(String id, Post Function(Post post) change) {
    if (state[id] case final post?) state = {...state, id: change(post)};
  }
}

final postBookProvider = NotifierProvider<PostBook, Map<String, Post>>(
  PostBook.new,
);

/// The part of a list that was loaded so far.
class LoadedPosts {
  const LoadedPosts({
    required this.ids,
    required this.last,
    required this.hasMore,
    this.loadingMore = false,
    this.moreFailed = false,
  });

  final List<String> ids;

  /// The last post as the server sent it: the next page starts after it.
  final Post? last;
  final bool hasMore;
  final bool loadingMore;

  /// Loading the next page failed; [PostListNotifier.loadMore] tries again.
  final bool moreFailed;

  LoadedPosts _with({bool loadingMore = false, bool moreFailed = false}) =>
      LoadedPosts(
        ids: ids,
        last: last,
        hasMore: hasMore,
        loadingMore: loadingMore,
        moreFailed: moreFailed,
      );
}

/// A list of posts, a page at a time. Invalidate to start again.
class PostListNotifier extends AsyncNotifier<LoadedPosts> {
  PostListNotifier(this.list);

  final PostList list;

  @override
  Future<LoadedPosts> build() async {
    final userId = ref.watch(authUserIdProvider);
    if (list == PostList.mine && userId == null) {
      return const LoadedPosts(ids: [], last: null, hasMore: false);
    }
    final page = await ref.watch(communityRepositoryProvider).fetchPosts(list);
    if (ref.mounted) ref.read(postBookProvider.notifier).addAll(page);
    return LoadedPosts(
      ids: [for (final post in page) post.id],
      last: page.lastOrNull,
      hasMore: page.length == kPostsPageSize,
    );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || state.isLoading) return;
    if (!current.hasMore || current.loadingMore) return;
    final loading = current._with(loadingMore: true);
    state = AsyncData(loading);
    AsyncData<LoadedPosts> result;
    try {
      final page = await ref
          .read(communityRepositoryProvider)
          .fetchPosts(list, after: current.last);
      if (!ref.mounted || !identical(state.value, loading)) return;
      ref.read(postBookProvider.notifier).addAll(page);
      final known = current.ids.toSet();
      result = AsyncData(
        LoadedPosts(
          ids: [
            ...current.ids,
            // The order of the top posts may have changed in between.
            for (final post in page)
              if (!known.contains(post.id)) post.id,
          ],
          last: page.lastOrNull ?? current.last,
          hasMore: page.length == kPostsPageSize,
        ),
      );
    } on Object {
      // Reloaded in the meantime: the list starts again anyway.
      if (!ref.mounted || !identical(state.value, loading)) return;
      result = AsyncData(current._with(moreFailed: true));
    }
    state = result;
  }
}

final postListProvider =
    AsyncNotifierProvider.family<PostListNotifier, LoadedPosts, PostList>(
      PostListNotifier.new,
      retry: _noRetry,
    );

/// The event of this week; null when there is none. Read again when the app
/// comes back to the foreground: the week may be over.
final currentEventProvider = FutureProvider<CurrentEvent?>((ref) {
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return ref.watch(communityRepositoryProvider).currentEvent();
}, retry: _noRetry);

/// The past events loaded so far, newest first.
class PastEvents {
  const PastEvents({
    required this.events,
    required this.hasMore,
    this.loadingMore = false,
  });

  final List<WeeklyEvent> events;
  final bool hasMore;
  final bool loadingMore;
}

class PastEventsNotifier extends AsyncNotifier<PastEvents> {
  @override
  Future<PastEvents> build() async {
    if (ref.watch(authUserIdProvider) == null) {
      return const PastEvents(events: [], hasMore: false);
    }
    return _with(
      const [],
      await ref.watch(communityRepositoryProvider).pastEvents(),
    );
  }

  static PastEvents _with(List<WeeklyEvent> known, List<WeeklyEvent> page) =>
      PastEvents(
        events: [...known, ...page],
        hasMore: page.length == kPastEventsPageSize,
      );

  /// Returns false when it failed; it can be tried again then.
  Future<bool> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return true;
    state = AsyncData(
      PastEvents(events: current.events, hasMore: true, loadingMore: true),
    );
    try {
      final page = await ref
          .read(communityRepositoryProvider)
          .pastEvents(after: current.events.last);
      if (ref.mounted) state = AsyncData(_with(current.events, page));
      return true;
    } on Object {
      if (ref.mounted) state = AsyncData(current);
      return false;
    }
  }
}

final pastEventsProvider =
    AsyncNotifierProvider.autoDispose<PastEventsNotifier, PastEvents>(
      PastEventsNotifier.new,
      retry: _noRetry,
    );

/// The drawing of a post, for its own screen.
final postStrokesProvider = FutureProvider.autoDispose
    .family<List<Stroke>, String>(
      (ref, postId) =>
          ref.watch(communityRepositoryProvider).postStrokes(postId),
      retry: _noRetry,
    );

/// The small picture of a post, as a PNG.
final postThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List, String>(
      (ref, postId) => ref
          .watch(postThumbnailsProvider)
          .load(postId, isWanted: () => ref.mounted),
      retry: _noRetry,
    );

/// What of a board was published. Invalidate after publishing.
final boardPostsProvider = FutureProvider.autoDispose
    .family<List<BoardPost>, String>((ref, boardId) {
      ref.watch(authUserIdProvider);
      return ref.watch(communityRepositoryProvider).boardPosts(boardId);
    }, retry: _noRetry);

/// The post of one work; null while it was never published.
final publishedWorkProvider = Provider.autoDispose.family<BoardPost?, WorkRef>(
  (ref, work) => ref
      .watch(boardPostsProvider(work.boardId))
      .value
      ?.where((post) => post.work == work)
      .firstOrNull,
);

/// The inbox: works of this user that someone else published. Read again when
/// the app comes back to the foreground.
class NoticesNotifier extends AsyncNotifier<List<PostNotice>> {
  @override
  Future<List<PostNotice>> build() async {
    if (ref.watch(authUserIdProvider) == null) return const [];
    final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(lifecycle.dispose);
    final notices = await ref.watch(communityRepositoryProvider).notices();
    if (ref.mounted) {
      ref.read(postBookProvider.notifier).addAll([
        for (final notice in notices) notice.post,
      ]);
    }
    return notices;
  }

  /// The user has read the list.
  Future<void> markSeen() async {
    final notices = state.value;
    if (notices == null || notices.every((n) => n.seen)) return;
    try {
      // Newest first.
      await ref
          .read(communityRepositoryProvider)
          .markNoticesSeen(notices.first.id);
      if (!ref.mounted) return;
      state = AsyncData([for (final notice in notices) notice.asSeen()]);
    } on Object {
      // They stay new until the next time.
    }
  }
}

final noticesProvider =
    AsyncNotifierProvider<NoticesNotifier, List<PostNotice>>(
      NoticesNotifier.new,
      retry: _noRetry,
    );

/// New entries in the inbox.
final unseenNoticesProvider = Provider<int>(
  (ref) => ref.watch(noticesProvider).value?.where((n) => !n.seen).length ?? 0,
);

/// Everything a user does with posts. Each method returns what went wrong, or
/// null.
class CommunityActions {
  const CommunityActions(this._ref);

  final Ref _ref;

  CommunityRepository get _repository => _ref.read(communityRepositoryProvider);
  PostBook get _book => _ref.read(postBookProvider.notifier);

  /// A post that turns out to be gone also leaves the feeds.
  Future<BoardFailureException?> _try(
    Future<void> Function() action, {
    String? postId,
  }) async {
    try {
      await action();
      return null;
    } on BoardFailureException catch (error) {
      if (postId != null && error.failure == BoardFailure.postNotFound) {
        _book.change(postId, (p) => p.copyWith(dismissed: true));
      }
      return error;
    } on Object catch (error) {
      return BoardFailureException(BoardFailure.unknown, error);
    }
  }

  Future<BoardFailureException?> publish(
    WorkRef work, {
    required bool showName,
    String? eventWeek,
    String? title,
  }) async {
    final error = await _try(
      () => _repository.publish(
        work,
        showName: showName,
        eventWeek: eventWeek,
        title: title,
      ),
    );
    switch (error?.failure) {
      case null:
        _ref
          ..invalidate(postListProvider(PostList.newest))
          ..invalidate(postListProvider(PostList.mine))
          ..invalidate(boardPostsProvider(work.boardId))
          ..invalidate(progressProvider);
        if (eventWeek != null) {
          _ref.invalidate(postListProvider(PostList.event(eventWeek)));
        }
      case BoardFailure.eventOver:
        _ref.invalidate(currentEventProvider);
      case BoardFailure.alreadyPublished || BoardFailure.workWithdrawn:
        _ref.invalidate(boardPostsProvider(work.boardId));
      case _:
        break;
    }
    return error;
  }

  Future<BoardFailureException?> addTitle(String postId, String title) async {
    final error = await _try(() async {
      final saved = await _repository.addTitle(postId, title);
      _book.change(postId, (p) => p.copyWith(title: saved, canAddTitle: false));
    }, postId: postId);
    if (error?.failure == BoardFailure.titleNotAvailable) {
      // What is known of the post is out of date.
      _ref.invalidate(postListProvider(PostList.mine));
    }
    return error;
  }

  Future<BoardFailureException?> withdraw(String postId) => _try(() async {
    await _repository.withdraw(postId);
    _book.change(postId, (p) => p.copyWith(status: PostStatus.withdrawn));
    _ref
      ..invalidate(boardPostsProvider)
      ..invalidate(postStrokesProvider(postId));
    await _ref.read(postThumbnailsProvider).remove(postId);
  }, postId: postId);

  /// Shows this user's own name on a post, or takes it off.
  Future<BoardFailureException?> setNameShown(
    String postId, {
    required bool shown,
  }) => _try(() async {
    final profile = shown
        ? await _ref.read(currentProfileProvider.future)
        : null;
    await _repository.setNameShown(postId, shown: shown);
    _book.change(postId, (p) => p.withMyName(profile));
    _ref.invalidate(boardPostsProvider);
  }, postId: postId);

  /// Shows the change at once, and takes it back when the server refuses.
  Future<BoardFailureException?> react(
    String postId,
    PostReaction reaction, {
    required bool on,
  }) async {
    _book.change(postId, (p) => p.withReaction(reaction, on: on));
    final error = await _try(() async {
      final counts = await _repository.setReaction(postId, reaction, on: on);
      _book.change(
        postId,
        // Another reaction may be on its way: only this count is news.
        (p) => p.copyWith(
          reactions: {...p.reactions, reaction: counts[reaction] ?? 0},
        ),
      );
    }, postId: postId);
    if (error != null) {
      _book.change(postId, (p) => p.withReaction(reaction, on: !on));
    }
    return error;
  }

  /// Hides a post for this user, or shows it again.
  Future<BoardFailureException?> setHidden(
    String postId, {
    required bool hidden,
  }) => _try(() async {
    await _repository.setHidden(postId, hidden: hidden);
    _book.change(postId, (p) => p.copyWith(dismissed: hidden));
  }, postId: postId);

  /// Reports a post, which hides it for this user too.
  Future<BoardFailureException?> report(
    String postId,
    ReportReason reason,
  ) async {
    final error = await _try(
      () => _repository.report(postId, reason),
      postId: postId,
    );
    if (error == null || error.failure == BoardFailure.alreadyReported) {
      _book.change(postId, (p) => p.copyWith(dismissed: true));
    }
    return error;
  }
}

final communityActionsProvider = Provider<CommunityActions>(
  CommunityActions.new,
);
