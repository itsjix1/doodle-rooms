import 'dart:async';
import 'dart:convert';

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/data/post_thumbnails.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/domain/weekly_event.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart'
    show Bilingual;

import 'fake_challenge.dart' show testStroke;
import 'fake_scrapbook.dart';

/// The smallest PNG there is: widget tests cannot paint real ones.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

class FakePost {
  FakePost({
    required this.id,
    required this.kind,
    required this.createdAt,
    required this.artists,
    this.work,
    this.publisherId,
    this.idea,
    this.eventWeek,
    this.title,
  });

  final String id;
  final PostKind kind;
  final DateTime createdAt;
  final WorkRef? work;
  final String? publisherId;
  final PostIdea? idea;
  final String? eventWeek;
  String? title;

  /// A moderator took the title away.
  bool titleCleared = false;

  /// Display names by user id.
  final Map<String, String> artists;
  final Set<String> named = {};
  PostStatus status = PostStatus.published;

  /// User ids by reaction.
  final Map<PostReaction, Set<String>> reactions = {
    for (final reaction in PostReaction.values) reaction: {},
  };
  final Map<String, ReportReason> reports = {};
  final Set<String> hiddenBy = {};

  Map<PostReaction, int> get counts => {
    for (final MapEntry(:key, :value) in reactions.entries) key: value.length,
  };

  int get total => counts.values.fold(0, (sum, count) => sum + count);

  Post seenBy(String? userId) => Post(
    id: id,
    kind: kind,
    status: status,
    createdAt: createdAt,
    reactionCount: total,
    title: status == PostStatus.withdrawn ? null : title,
    canAddTitle:
        userId != null &&
        publisherId == userId &&
        status == PostStatus.published &&
        title == null &&
        !titleCleared,
    idea: idea,
    credits: [
      for (final id in artists.keys)
        if (named.contains(id))
          PostCredit(name: artists[id], isMe: id == userId),
      for (final id in artists.keys)
        if (!named.contains(id)) PostCredit(isMe: id == userId),
    ],
    nameShown: artists.containsKey(userId) ? named.contains(userId) : null,
    reactions: counts,
    myReactions: {
      for (final MapEntry(:key, :value) in reactions.entries)
        if (value.contains(userId)) key,
    },
  );
}

/// An event that ends [left] from now, or ended that long ago.
WeeklyEvent fakeEvent({
  String week = '2026-12-21',
  Duration left = const Duration(days: 5, hours: 3),
  Bilingual theme = const Bilingual('ما يراه القمر', 'What the moon sees'),
}) {
  final endsAt = DateTime.now().add(left);
  return WeeklyEvent(
    week: week,
    theme: theme,
    startsAt: endsAt.subtract(const Duration(days: 7)),
    endsAt: endsAt,
  );
}

/// The community in memory, with the rules of the database. Several users
/// can share one through [as].
class FakeCommunityServer {
  final List<FakePost> posts = [];

  /// Who has a part in a work that can be published, by user id.
  final Map<WorkRef, Map<String, String>> works = {};

  final List<({int id, String userId, String postId, bool seen})> inbox = [];

  /// The next calls fail with these, one per call, before anything changes.
  final List<BoardFailureException> failures = [];

  /// Reading posts fails with it until it is cleared.
  BoardFailure? readFailure;

  /// When set, reactions wait for it.
  Completer<void>? reactionGate;

  /// The event of this week; none unless a test sets one.
  WeeklyEvent? event;

  /// Newest first.
  final List<WeeklyEvent> pastEvents = [];

  /// Reading the events fails with it until it is cleared.
  BoardFailure? eventFailure;

  final List<String> calls = [];
  final List<({PostList list, String? afterId, int limit})> pages = [];
  var _next = 1;

  FakeCommunityRepository as(String? userId) =>
      FakeCommunityRepository(this, userId);

  FakePost post(String id) => posts.firstWhere((p) => p.id == id);

  /// Adds a post that is [age] old.
  FakePost addPost({
    PostKind kind = PostKind.board,
    Map<String, String> artists = const {'u9': 'نورة'},
    Set<String> named = const {},
    Duration age = const Duration(hours: 1),
    PostIdea? idea,
    WorkRef? work,
    String? publisherId,
    String? eventWeek,
    String? title,
  }) {
    final post = FakePost(
      id: 'post-${_next++}',
      kind: kind,
      createdAt: DateTime.now().subtract(age),
      artists: Map.of(artists),
      work: work,
      publisherId: publisherId ?? artists.keys.first,
      idea: idea,
      eventWeek: eventWeek,
      title: title,
    )..named.addAll(named);
    posts.add(post);
    return post;
  }

  /// Tells everyone but the publisher.
  void sendNotices(FakePost post) {
    for (final userId in post.artists.keys) {
      if (userId == post.publisherId) continue;
      inbox.add((id: _next++, userId: userId, postId: post.id, seen: false));
    }
  }
}

class FakeCommunityRepository implements CommunityRepository {
  FakeCommunityRepository(this.server, this.userId);

  final FakeCommunityServer server;

  /// Null for a guest.
  final String? userId;

  Never _fail(BoardFailure failure) => throw BoardFailureException(failure);

  void _call(String name) {
    server.calls.add(name);
    if (server.failures.isNotEmpty) throw server.failures.removeAt(0);
  }

  String _user(String name) {
    _call(name);
    return userId ?? _fail(BoardFailure.notSignedIn);
  }

  FakePost _credited(String postId, String user) {
    final post = server.posts.where((p) => p.id == postId).firstOrNull;
    if (post == null) _fail(BoardFailure.postNotFound);
    if (!post.artists.containsKey(user)) _fail(BoardFailure.notCredited);
    if (post.status == PostStatus.withdrawn) _fail(BoardFailure.workWithdrawn);
    return post;
  }

  FakePost _published(String postId) =>
      server.posts
          .where((p) => p.id == postId && p.status == PostStatus.published)
          .firstOrNull ??
      _fail(BoardFailure.postNotFound);

  @override
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  }) async {
    _call('posts');
    server.pages.add((list: list, afterId: after?.id, limit: limit));
    if (server.readFailure case final failure?) _fail(failure);
    final week = DateTime.now().subtract(const Duration(days: 7));
    final found =
        [
          for (final post in server.posts)
            if (switch (list) {
              PostList.newest =>
                post.status == PostStatus.published &&
                    !post.hiddenBy.contains(userId),
              PostList.top =>
                post.status == PostStatus.published &&
                    !post.hiddenBy.contains(userId) &&
                    post.total > 0 &&
                    post.createdAt.isAfter(week),
              PostList.mine =>
                post.artists.containsKey(userId) &&
                    post.status != PostStatus.withdrawn,
              PostList(:final week) =>
                post.eventWeek == week &&
                    post.status == PostStatus.published &&
                    !post.hiddenBy.contains(userId),
            })
              post.seenBy(userId),
        ]..sort((a, b) {
          if (list == PostList.top && a.reactionCount != b.reactionCount) {
            return b.reactionCount.compareTo(a.reactionCount);
          }
          return b.createdAt.compareTo(a.createdAt);
        });
    final start = after == null
        ? 0
        : found.indexWhere((p) => p.id == after.id) + 1;
    return found.skip(start).take(limit).toList();
  }

  @override
  Future<List<Stroke>> postStrokes(String postId) async {
    _call('strokes');
    if (server.readFailure case final failure?) _fail(failure);
    final post = server.posts.where((p) => p.id == postId).firstOrNull;
    if (post == null ||
        post.status == PostStatus.withdrawn ||
        (post.status != PostStatus.published &&
            !post.artists.containsKey(userId))) {
      _fail(BoardFailure.postNotFound);
    }
    return [testStroke('$postId-1').withSeq(1)];
  }

  @override
  Future<CurrentEvent?> currentEvent() async {
    if (server.eventFailure case final failure?) _fail(failure);
    final event = server.event;
    return event == null
        ? null
        : CurrentEvent(event: event, clockOffset: Duration.zero);
  }

  @override
  Future<List<WeeklyEvent>> pastEvents({WeeklyEvent? after}) async {
    if (server.eventFailure case final failure?) _fail(failure);
    final start = after == null
        ? 0
        : server.pastEvents.indexWhere((e) => e.week == after.week) + 1;
    return server.pastEvents.skip(start).take(kPastEventsPageSize).toList();
  }

  @override
  Future<void> publish(
    WorkRef work, {
    required bool showName,
    String? eventWeek,
    String? title,
  }) async {
    final user = _user('publish');
    if (eventWeek != null && eventWeek != server.event?.week) {
      _fail(BoardFailure.eventOver);
    }
    final artists = server.works[work];
    if (artists == null) _fail(BoardFailure.notPublishable);
    final known = server.posts.where((p) => p.work == work).firstOrNull;
    if (known != null) {
      _fail(
        known.status == PostStatus.withdrawn
            ? BoardFailure.workWithdrawn
            : BoardFailure.alreadyPublished,
      );
    }
    final post = server.addPost(
      kind: switch (work) {
        WorkRef(drawingId: String()) => PostKind.versus,
        WorkRef(roundId: String()) => PostKind.team,
        _ => PostKind.board,
      },
      artists: artists,
      named: {if (showName) user},
      age: Duration.zero,
      work: work,
      publisherId: user,
      eventWeek: eventWeek,
      title: title,
    );
    server.sendNotices(post);
  }

  @override
  Future<String> addTitle(String postId, String title) async {
    final user = _user('title');
    final post = _credited(postId, user);
    if (!post.seenBy(user).canAddTitle) _fail(BoardFailure.titleNotAvailable);
    return post.title = title;
  }

  @override
  Future<void> withdraw(String postId) async {
    _credited(postId, _user('withdraw')).status = PostStatus.withdrawn;
  }

  @override
  Future<void> setNameShown(String postId, {required bool shown}) async {
    final user = _user('name');
    final post = _credited(postId, user);
    shown ? post.named.add(user) : post.named.remove(user);
  }

  @override
  Future<Map<PostReaction, int>> setReaction(
    String postId,
    PostReaction reaction, {
    required bool on,
  }) async {
    await server.reactionGate?.future;
    final user = _user('react');
    final given = _published(postId).reactions[reaction]!;
    on ? given.add(user) : given.remove(user);
    return server.post(postId).counts;
  }

  @override
  Future<void> setHidden(String postId, {required bool hidden}) async {
    final user = _user('hide');
    final by = _published(postId).hiddenBy;
    hidden ? by.add(user) : by.remove(user);
  }

  @override
  Future<void> report(String postId, ReportReason reason) async {
    final user = _user('report');
    final post = _published(postId);
    if (post.artists.containsKey(user)) _fail(BoardFailure.ownPost);
    if (post.reports.containsKey(user)) _fail(BoardFailure.alreadyReported);
    post.reports[user] = reason;
    post.hiddenBy.add(user);
    if (post.reports.length >= 3) post.status = PostStatus.hidden;
  }

  @override
  Future<List<BoardPost>> boardPosts(String boardId) async {
    final user = _user('boardPosts');
    return [
      for (final post in server.posts)
        if (post.work case final work? when work.boardId == boardId)
          if (work.drawingId == null || post.artists.containsKey(user))
            BoardPost(
              id: post.id,
              work: work,
              status: post.status,
              nameShown: post.artists.containsKey(user)
                  ? post.named.contains(user)
                  : null,
            ),
    ];
  }

  @override
  Future<List<PostNotice>> notices() async {
    final user = _user('notices');
    if (server.readFailure case final failure?) _fail(failure);
    return [
      for (final notice in server.inbox.reversed)
        if (notice.userId == user)
          PostNotice(
            id: notice.id,
            seen: notice.seen,
            post: server.post(notice.postId).seenBy(user),
          ),
    ];
  }

  @override
  Future<void> markNoticesSeen(int lastId) async {
    final user = _user('seen');
    for (final (i, notice) in server.inbox.indexed) {
      if (notice.userId != user || notice.id > lastId) continue;
      server.inbox[i] = (
        id: notice.id,
        userId: user,
        postId: notice.postId,
        seen: true,
      );
    }
  }
}

/// Everything the community needs in a widget test.
class FakeCommunity {
  final FakeCommunityServer server = FakeCommunityServer();
  final MemoryMediaCache cache = MemoryMediaCache();

  /// Pages opened in the browser.
  final List<Uri> opened = [];
  bool canOpen = true;

  PostThumbnails thumbnails(CommunityRepository repository) => PostThumbnails(
    loadStrokes: repository.postStrokes,
    cache: cache,
    render: (_) async => tinyPng,
  );

  Future<bool> open(Uri url) async {
    if (canOpen) opened.add(url);
    return canOpen;
  }
}
