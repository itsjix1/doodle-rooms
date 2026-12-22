import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/data/strokes_repository.dart' show kStrokesPageSize;
import '../../canvas/domain/stroke.dart';
import '../domain/post.dart';
import 'avatar_book.dart';

/// The lists of posts the app shows.
enum PostList {
  /// Every post, newest first.
  newest,

  /// Posts of the last 7 days with the most reactions.
  top,

  /// The posts this user has a part in, newest first.
  mine,
}

/// The community gallery. Guests can read [PostList.newest] and
/// [PostList.top] and [postStrokes]; everything else needs an account.
///
/// Every method throws [BoardFailureException] on failure.
abstract interface class CommunityRepository {
  /// At most [limit] posts of [list], those after [after]. A page shorter
  /// than [limit] is the last one.
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  });

  /// The whole drawing of a post.
  Future<List<Stroke>> postStrokes(String postId);

  /// Publishes [work]. [showName] is about this user's own name only.
  Future<void> publish(WorkRef work, {required bool showName});

  /// Takes a post back, for good.
  Future<void> withdraw(String postId);

  Future<void> setNameShown(String postId, {required bool shown});

  /// Gives or takes back a reaction, and returns the new counts.
  Future<Map<PostReaction, int>> setReaction(
    String postId,
    PostReaction reaction, {
    required bool on,
  });

  /// Hides a post for this user only.
  Future<void> setHidden(String postId, {required bool hidden});

  Future<void> report(String postId, ReportReason reason);

  /// What of [boardId] was published, withdrawn posts included.
  Future<List<BoardPost>> boardPosts(String boardId);

  /// The newest notices first.
  Future<List<PostNotice>> notices();

  /// Marks the notices up to [lastId] as seen.
  Future<void> markNoticesSeen(int lastId);
}

class SupabaseCommunityRepository implements CommunityRepository {
  SupabaseCommunityRepository(this._client);

  final SupabaseClient _client;
  final AvatarBook _avatars = AvatarBook();

  Future<T> _rpc<T>(
    String function,
    Map<String, dynamic>? params,
    T Function(dynamic result) parse,
  ) async {
    try {
      return parse(await _client.rpc<dynamic>(function, params: params));
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(
        mapBoardError(error),
        error,
        boardRetryAfter(error),
      );
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic result) => [
    for (final row in result as List<dynamic>)
      Map<String, dynamic>.from(row as Map),
  ];

  /// Reads the list [name] of a response that has its avatars next to it.
  List<T> _withAvatars<T>(
    dynamic result,
    String name,
    T Function(Map<String, dynamic> row, FindAvatar find) parse,
  ) {
    final json = Map<String, dynamic>.from(result as Map);
    final find = _avatars.read(
      Map<String, dynamic>.from(json['avatars'] as Map),
    );
    return [for (final row in _rows(json[name])) parse(row, find)];
  }

  @override
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  }) => _rpc(list == PostList.mine ? 'my_posts' : 'get_community_feed', {
    if (list != PostList.mine) 'p_feed': list.name,
    'p_limit': limit,
    // Without it the server answers as older apps expect.
    'p_avatars': true,
    if (after != null) ...{
      'p_before_created_at': after.createdAt.toUtc().toIso8601String(),
      'p_before_id': after.id,
      if (list == PostList.top) 'p_before_reactions': after.reactionCount,
    },
  }, (result) => _withAvatars(result, 'posts', Post.fromJson));

  @override
  Future<List<Stroke>> postStrokes(String postId) async {
    final strokes = <Stroke>[];
    while (true) {
      final page = await _rpc('get_post_strokes', {
        'p_post_id': postId,
        'p_after_seq': strokes.lastOrNull?.seq ?? 0,
        'p_limit': kStrokesPageSize,
      }, (result) => [for (final row in _rows(result)) Stroke.fromJson(row)]);
      strokes.addAll(page);
      if (page.length < kStrokesPageSize) return strokes;
    }
  }

  @override
  Future<void> publish(WorkRef work, {required bool showName}) =>
      _rpc('publish_work', {
        'p_board_id': work.boardId,
        'p_round_id': work.roundId,
        'p_drawing_id': work.drawingId,
        'p_show_name': showName,
      }, (_) {});

  @override
  Future<void> withdraw(String postId) =>
      _rpc('withdraw_post', {'p_post_id': postId}, (_) {});

  @override
  Future<void> setNameShown(String postId, {required bool shown}) => _rpc(
    'set_post_name_shown',
    {'p_post_id': postId, 'p_shown': shown},
    (_) {},
  );

  @override
  Future<Map<PostReaction, int>> setReaction(
    String postId,
    PostReaction reaction, {
    required bool on,
  }) => _rpc('set_post_reaction', {
    'p_post_id': postId,
    'p_reaction': reaction.name,
    'p_on': on,
  }, reactionCountsFromJson);

  @override
  Future<void> setHidden(String postId, {required bool hidden}) => _rpc(
    'set_post_hidden',
    {'p_post_id': postId, 'p_hidden': hidden},
    (_) {},
  );

  @override
  Future<void> report(String postId, ReportReason reason) => _rpc(
    'report_post',
    {'p_post_id': postId, 'p_reason': reason.code},
    (_) {},
  );

  @override
  Future<List<BoardPost>> boardPosts(String boardId) => _rpc(
    'get_board_posts',
    {'p_board_id': boardId},
    (result) => [
      for (final row in _rows(result)) BoardPost.fromJson(boardId, row),
    ],
  );

  @override
  Future<List<PostNotice>> notices() => _rpc('my_post_notices', {
    'p_avatars': true,
  }, (result) => _withAvatars(result, 'notices', PostNotice.fromJson));

  @override
  Future<void> markNoticesSeen(int lastId) =>
      _rpc('mark_post_notices_seen', {'p_last_id': lastId}, (_) {});
}
