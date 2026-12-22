import 'package:material_ui/material_ui.dart';

import '../../auth/domain/profile.dart' show parseHexColor;
import '../../avatar/domain/avatar.dart';

/// Kind of board.
enum BoardType {
  free,
  scrapbook,
  challenge;

  /// Boards of this type have no public option and are never in quick match.
  bool get isAlwaysPrivate => this == BoardType.scrapbook;

  static BoardType fromName(String? name) => BoardType.values.firstWhere(
    (type) => type.name == name,
    orElse: () => BoardType.free,
  );
}

enum BoardVisibility {
  private,
  public;

  static BoardVisibility fromName(String? name) =>
      name == 'public' ? BoardVisibility.public : BoardVisibility.private;
}

enum BoardStatus {
  active,
  finished,
  expired;

  static BoardStatus fromName(String? name) => BoardStatus.values.firstWhere(
    (status) => status.name == name,
    orElse: () => BoardStatus.expired,
  );
}

enum BoardRole {
  admin,
  member;

  static BoardRole fromName(String? name) =>
      name == 'admin' ? BoardRole.admin : BoardRole.member;
}

/// Limits shared with the database (see the boards migration).
const int kBoardTitleMaxLength = 40;
const int kBoardMinPlayers = 2;
const int kBoardMaxPlayers = 4;

/// Days without activity after which a board ends.
const int kBoardInactivityDays = 7;

/// A board (room), as returned by the board RPCs and the boards table.
class Board {
  const Board({
    required this.id,
    required this.code,
    required this.type,
    required this.title,
    required this.maxPlayers,
    required this.visibility,
    required this.status,
    required this.ownerId,
    required this.lastActivityAt,
    required this.createdAt,
    this.finishedAt,
  });

  factory Board.fromJson(Map<String, dynamic> json) => Board(
    id: json['id'] as String,
    code: json['code'] as String,
    type: BoardType.fromName(json['type'] as String?),
    title: json['title'] as String,
    maxPlayers: (json['max_players'] as num).toInt(),
    visibility: BoardVisibility.fromName(json['visibility'] as String?),
    status: BoardStatus.fromName(json['status'] as String?),
    ownerId: json['owner_id'] as String,
    lastActivityAt: DateTime.parse(json['last_activity_at'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
    finishedAt: switch (json['finished_at']) {
      final String value => DateTime.parse(value),
      _ => null,
    },
  );

  final String id;
  final String code;
  final BoardType type;
  final String title;
  final int maxPlayers;
  final BoardVisibility visibility;
  final BoardStatus status;
  final String ownerId;
  final DateTime lastActivityAt;
  final DateTime createdAt;

  /// When the board finished or expired; null while it is active.
  final DateTime? finishedAt;

  bool get isFinished => status == BoardStatus.finished;

  /// Active, but no activity for [kBoardInactivityDays]: closed as if
  /// expired (the server marks it so within the hour).
  bool isLive({DateTime? now}) =>
      status == BoardStatus.active &&
      (now ?? DateTime.now()).difference(lastActivityAt) <
          const Duration(days: kBoardInactivityDays);
}

/// One of the current user's boards, as listed by `my_boards()`.
class MyBoard {
  const MyBoard({
    required this.board,
    required this.role,
    required this.memberCount,
    this.deletionPending = false,
    this.deletionVoted = false,
  });

  factory MyBoard.fromJson(Map<String, dynamic> json) => MyBoard(
    board: Board.fromJson(json),
    role: BoardRole.fromName(json['role'] as String?),
    memberCount: (json['member_count'] as num).toInt(),
    deletionPending: json['deletion_pending'] as bool? ?? false,
    deletionVoted: json['deletion_voted'] as bool? ?? false,
  );

  final Board board;
  final BoardRole role;
  final int memberCount;

  /// The members are asked to delete this board for everyone.
  final bool deletionPending;

  /// The user has said yes to that.
  final bool deletionVoted;
}

/// A member of a board with their public profile fields.
class BoardMember {
  const BoardMember({
    required this.userId,
    required this.role,
    required this.joinedAt,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    this.avatar = Avatar.none,
    this.frame,
    this.title,
  });

  factory BoardMember.fromJson(Map<String, dynamic> json) => BoardMember(
    userId: json['user_id'] as String,
    role: BoardRole.fromName(json['role'] as String?),
    joinedAt: DateTime.parse(json['joined_at'] as String),
    username: json['username'] as String,
    displayName: json['display_name'] as String,
    avatarColor: parseHexColor(json['avatar_color'] as String?),
    avatar: Avatar.fromJson(json),
    frame: json['equipped_frame'] as String?,
    title: json['equipped_title'] as String?,
  );

  final String userId;
  final BoardRole role;
  final DateTime joinedAt;
  final String username;
  final String displayName;
  final Color avatarColor;
  final Avatar avatar;

  /// Ids of the frame and the title they wear.
  final String? frame;
  final String? title;

  bool get isAdmin => role == BoardRole.admin;
}

/// Everything the room screen shows: the board and its members, earliest
/// joined first.
class BoardRoom {
  const BoardRoom({required this.board, required this.members});

  final Board board;
  final List<BoardMember> members;

  /// Role of [userId] in this board, or null when they are not a member.
  BoardRole? roleOf(String? userId) {
    for (final member in members) {
      if (member.userId == userId) return member.role;
    }
    return null;
  }
}

/// Votes to finish a board, as `vote_finish()` and `cancel_finish_vote()`
/// return them.
class FinishVoteResult {
  const FinishVoteResult({
    required this.status,
    required this.voteCount,
    required this.memberCount,
    required this.voted,
  });

  factory FinishVoteResult.fromJson(Map<String, dynamic> json) =>
      FinishVoteResult(
        status: BoardStatus.fromName(json['status'] as String?),
        voteCount: (json['vote_count'] as num).toInt(),
        memberCount: (json['member_count'] as num).toInt(),
        voted: json['voted'] as bool,
      );

  final BoardStatus status;
  final int voteCount;
  final int memberCount;

  /// Whether the caller's vote is counted.
  final bool voted;

  bool get finished => status == BoardStatus.finished;
}

/// A board finishes when more than half of its members vote for it.
bool finishVotesReachMajority(int votes, int members) =>
    members > 0 && votes * 2 > members;
