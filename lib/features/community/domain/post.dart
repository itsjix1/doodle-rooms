import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/domain/profile.dart' show Profile, parseHexColor;
import '../../avatar/domain/avatar.dart';
import '../../challenge/domain/challenge.dart' show PromptMood;

/// Limits shared with the database (see the community migrations).
const int kPublishLimitPerDay = 6;
const int kReportLimitPerDay = 20;

/// Posts of a feed loaded at once.
const int kPostsPageSize = 10;

/// What was drawn: a whole free board, the canvas of a team round, or one
/// drawing of a versus round.
enum PostKind { board, team, versus }

enum PostStatus {
  published,

  /// Reported by several users; waits for a moderator. Only its artists see
  /// it.
  hidden,

  /// Taken down by a moderator.
  removed,

  /// Taken back by one of its artists, for good.
  withdrawn;

  /// Whether its artists can still change anything about it.
  bool get canWithdraw => this != withdrawn;
}

enum PostReaction {
  love('❤️'),
  creative('✨'),
  funny('😂'),
  cute('🌸');

  const PostReaction(this.emoji);

  final String emoji;
}

enum ReportReason {
  inappropriate('inappropriate'),
  hateful('hateful'),
  personalInfo('personal_info'),
  spam('spam'),
  other('other');

  const ReportReason(this.code);

  /// Its name on the server.
  final String code;
}

/// The title of a post as the server stores it, like that of a board. Null when
/// there is nothing in it.
String? normalizePostTitle(String title) {
  final text = title.trim().replaceAll(RegExp(r'\s+'), ' ');
  return text.isEmpty ? null : text;
}

/// The work a post shows, or would show.
@immutable
class WorkRef {
  /// A finished free board.
  const WorkRef.board(this.boardId) : roundId = null, drawingId = null;

  /// The drawing of a team round, or one drawing of a versus round.
  const WorkRef.round(this.boardId, String this.roundId, {this.drawingId});

  final String boardId;
  final String? roundId;
  final String? drawingId;

  @override
  bool operator ==(Object other) =>
      other is WorkRef &&
      other.boardId == boardId &&
      other.roundId == roundId &&
      other.drawingId == drawingId;

  @override
  int get hashCode => Object.hash(boardId, roundId, drawingId);

  @override
  String toString() => 'WorkRef($boardId, $roundId, $drawingId)';
}

/// The avatar of someone who shows their name, as the server lists it next to
/// the posts of a response.
@immutable
class CreditAvatar {
  const CreditAvatar({
    this.avatar = Avatar.none,
    this.color = AppColors.lavender,
    this.frame,
    this.title,
  });

  factory CreditAvatar.fromJson(Map<String, dynamic> json) => CreditAvatar(
    avatar: Avatar.fromJson(json),
    color: parseHexColor(json['avatar_color'] as String?),
    frame: json['equipped_frame'] as String?,
    title: json['equipped_title'] as String?,
  );

  static const CreditAvatar unknown = CreditAvatar();

  final Avatar avatar;
  final Color color;

  /// Ids of the frame and the title they wear.
  final String? frame;
  final String? title;
}

/// Finds the avatar a credit refers to by its key.
typedef FindAvatar = CreditAvatar? Function(String key);

/// Someone who has a part in a post. The server does not say who an anonymous
/// one is.
@immutable
class PostCredit {
  const PostCredit({
    this.name,
    this.isMe = false,
    this.avatar = Avatar.none,
    this.avatarColor = AppColors.lavender,
    this.frame,
    this.title,
  });

  /// Without a name there is no avatar, frame or title either: they could tell
  /// who it is.
  factory PostCredit.fromJson(Map<String, dynamic> json, FindAvatar find) {
    final name = json['name'] as String?;
    final isMe = json['me'] as bool? ?? false;
    if (name == null) return PostCredit(isMe: isMe);
    final avatar = switch (json['avatar']) {
      final String key => find(key) ?? CreditAvatar.unknown,
      _ => CreditAvatar.unknown,
    };
    return PostCredit(
      name: name,
      isMe: isMe,
      avatar: avatar.avatar,
      avatarColor: avatar.color,
      frame: avatar.frame,
      title: avatar.title,
    );
  }

  /// Null for "another artist".
  final String? name;
  final bool isMe;

  /// Only shown together with the [name].
  final Avatar avatar;
  final Color avatarColor;
  final String? frame;
  final String? title;
}

/// The idea that was drawn, when it is one of the app's.
@immutable
class PostIdea {
  const PostIdea({this.mood, required this.textAr, required this.textEn});

  factory PostIdea.fromJson(Map<String, dynamic> json) => PostIdea(
    mood: PromptMood.values.where((m) => m.name == json['mood']).firstOrNull,
    textAr: json['text_ar'] as String,
    textEn: json['text_en'] as String,
  );

  final PromptMood? mood;
  final String textAr;
  final String textEn;

  String text(String languageCode) => languageCode == 'ar' ? textAr : textEn;
}

/// A published work, as `post_json` returns it.
@immutable
class Post {
  const Post({
    required this.id,
    required this.kind,
    required this.status,
    required this.createdAt,
    required this.reactionCount,
    this.title,
    this.canAddTitle = false,
    this.idea,
    this.credits = const [],
    this.nameShown,
    this.reactions = const {},
    this.myReactions = const {},
    this.dismissed = false,
  });

  factory Post.fromJson(Map<String, dynamic> json, FindAvatar find) => Post(
    id: json['id'] as String,
    kind: PostKind.values.byName(json['kind'] as String),
    status: PostStatus.values.byName(json['status'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
    reactionCount: (json['reaction_count'] as num).toInt(),
    title: json['title'] as String?,
    canAddTitle: json['can_add_title'] as bool? ?? false,
    idea: switch (json['idea']) {
      final Map<dynamic, dynamic> idea => PostIdea.fromJson(
        Map<String, dynamic>.from(idea),
      ),
      _ => null,
    },
    credits: [
      for (final raw in json['credits'] as List<dynamic>)
        PostCredit.fromJson(Map<String, dynamic>.from(raw as Map), find),
    ],
    nameShown: json['name_shown'] as bool?,
    reactions: reactionCountsFromJson(json['reactions']),
    myReactions: {
      for (final name in json['my_reactions'] as List<dynamic>)
        ?PostReaction.values.where((r) => r.name == name).firstOrNull,
    },
  );

  final String id;
  final PostKind kind;
  final PostStatus status;
  final DateTime createdAt;

  /// Every reaction when the post was read; the order of the week's top
  /// posts, and where its next page starts.
  final int reactionCount;

  /// What its publisher called it; null when they did not. Not the title of the
  /// board, which stays with its members.
  final String? title;

  /// Whether this user published it and can still give it a title.
  final bool canAddTitle;

  /// Null for free boards, and for ideas members wrote themselves.
  final PostIdea? idea;
  final List<PostCredit> credits;

  /// Whether this user shows their name; null when they have no part in it.
  final bool? nameShown;
  final Map<PostReaction, int> reactions;
  final Set<PostReaction> myReactions;

  /// This user hid or reported it.
  final bool dismissed;

  /// Whether this user is one of its artists.
  bool get isMine => nameShown != null;

  /// Whether it belongs into a feed.
  bool get isInFeed => status == PostStatus.published && !dismissed;

  int count(PostReaction reaction) => reactions[reaction] ?? 0;

  Post copyWith({
    PostStatus? status,
    String? title,
    bool? canAddTitle,
    List<PostCredit>? credits,
    bool? nameShown,
    Map<PostReaction, int>? reactions,
    Set<PostReaction>? myReactions,
    bool? dismissed,
  }) => Post(
    id: id,
    kind: kind,
    status: status ?? this.status,
    createdAt: createdAt,
    reactionCount: reactionCount,
    title: title ?? this.title,
    canAddTitle: canAddTitle ?? this.canAddTitle,
    idea: idea,
    credits: credits ?? this.credits,
    nameShown: nameShown ?? this.nameShown,
    reactions: reactions ?? this.reactions,
    myReactions: myReactions ?? this.myReactions,
    dismissed: dismissed ?? this.dismissed,
  );

  /// With this user's [reaction] given or taken back.
  Post withReaction(PostReaction reaction, {required bool on}) {
    if (myReactions.contains(reaction) == on) return this;
    final change = on ? 1 : -1;
    return copyWith(
      reactions: {
        ...reactions,
        reaction: (count(reaction) + change).clamp(0, 1 << 31),
      },
      myReactions: on
          ? {...myReactions, reaction}
          : ({...myReactions}..remove(reaction)),
    );
  }

  /// With this user's own name and avatar shown as in [me], or neither when
  /// it is null.
  Post withMyName(Profile? me) => copyWith(
    nameShown: me != null,
    credits: [
      for (final credit in credits)
        if (!credit.isMe)
          credit
        else if (me == null)
          const PostCredit(isMe: true)
        else
          PostCredit(
            name: me.displayName,
            isMe: true,
            avatar: me.avatar,
            avatarColor: me.avatarColor,
            frame: me.frame,
            title: me.title,
          ),
    ],
  );
}

Map<PostReaction, int> reactionCountsFromJson(Object? json) => {
  for (final reaction in PostReaction.values)
    reaction: ((json as Map<dynamic, dynamic>)[reaction.name] as num? ?? 0)
        .toInt(),
};

/// "Your board was published", for someone who did not publish it.
@immutable
class PostNotice {
  const PostNotice({required this.id, required this.seen, required this.post});

  factory PostNotice.fromJson(Map<String, dynamic> json, FindAvatar find) =>
      PostNotice(
        id: (json['id'] as num).toInt(),
        seen: json['seen'] as bool,
        post: Post.fromJson(
          Map<String, dynamic>.from(json['post'] as Map),
          find,
        ),
      );

  final int id;
  final bool seen;
  final Post post;

  PostNotice asSeen() => PostNotice(id: id, seen: true, post: post);
}

/// What of a board was published, for its members.
@immutable
class BoardPost {
  const BoardPost({
    required this.id,
    required this.work,
    required this.status,
    required this.nameShown,
  });

  factory BoardPost.fromJson(String boardId, Map<String, dynamic> json) =>
      BoardPost(
        id: json['id'] as String,
        work: switch (json['round_id']) {
          final String roundId => WorkRef.round(
            boardId,
            roundId,
            drawingId: json['drawing_id'] as String?,
          ),
          _ => WorkRef.board(boardId),
        },
        status: PostStatus.values.byName(json['status'] as String),
        nameShown: json['name_shown'] as bool?,
      );

  final String id;
  final WorkRef work;
  final PostStatus status;

  /// Null for members who have no part in it: they joined later.
  final bool? nameShown;
}
