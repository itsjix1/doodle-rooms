import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;

import '../../auth/domain/profile.dart' show parseHexColor;
import '../../avatar/domain/avatar.dart';
import '../../boards/domain/board.dart';

/// Limits shared with the database (see the friends migration).
const int kMaxFriends = 200;
const int kFriendRequestsPerDay = 20;

/// How long looking people up stays blocked after too many names that do not
/// exist. Used when the server did not say how long.
const Duration kLookupWindow = Duration(hours: 1);

/// How long a text to search for people with is.
const int kFriendSearchMinLength = 2;
const int kFriendSearchMaxLength = 40;

/// Days until an invite to a board ends.
const int kBoardInviteDays = 7;

/// Somebody else, as their friends, the members of their boards and those who
/// may find them see them.
@immutable
class Person {
  const Person({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    this.avatar = Avatar.none,
    this.frame,
    this.title,
  });

  factory Person.fromJson(Map<String, dynamic> json) => Person(
    userId: json['user_id'] as String,
    username: json['username'] as String,
    displayName: json['display_name'] as String,
    avatarColor: parseHexColor(json['avatar_color'] as String?),
    avatar: Avatar.fromJson(json),
    frame: json['equipped_frame'] as String?,
    title: json['equipped_title'] as String?,
  );

  Person.ofMember(BoardMember member)
    : userId = member.userId,
      username = member.username,
      displayName = member.displayName,
      avatarColor = member.avatarColor,
      avatar = member.avatar,
      frame = member.frame,
      title = member.title;

  final String userId;
  final String username;
  final String displayName;
  final Color avatarColor;
  final Avatar avatar;

  /// Ids of the frame and the title they wear.
  final String? frame;
  final String? title;
}

/// Somebody who wants to be friends with this user.
typedef ReceivedRequest = ({String id, Person from});

/// Somebody this user asked. Only the username: they have not agreed to show
/// more.
typedef SentRequest = ({String id, String userId, String username});

/// Somebody this user blocked.
typedef BlockedUser = ({String userId, String username, String displayName});

/// What somebody is to this user.
enum Relation { none, friend, received, sent, blocked }

/// The text to search for as the server reads it: without the spaces around it
/// and an "@" in front. Empty when it is too short to search for.
String normalizeFriendSearch(String text) {
  final query = text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(RegExp('^@'), '')
      .trim();
  return query.runes.length < kFriendSearchMinLength ? '' : query;
}

/// Somebody a search found.
@immutable
class FoundUser {
  const FoundUser({
    required this.username,
    this.person,
    this.relation = Relation.none,
    this.requestId,
  });

  factory FoundUser.fromJson(Map<String, dynamic> json) => FoundUser(
    username: json['username'] as String,
    person: json['limited'] == true ? null : Person.fromJson(json),
    relation: switch (json['state']) {
      'friend' => Relation.friend,
      'received' => Relation.received,
      'sent' => Relation.sent,
      _ => Relation.none,
    },
    requestId: json['request_id'] as String?,
  );

  final String username;

  /// Null for somebody who does not want to be found by their name: only the
  /// username, which was typed in full, is known of them.
  final Person? person;
  final Relation relation;

  /// Their request, when the [relation] is [Relation.received].
  final String? requestId;

  FoundUser withRelation(Relation relation) =>
      FoundUser(username: username, person: person, relation: relation);
}

/// Everybody this user has to do with, as `my_friends()` returns them.
@immutable
class FriendList {
  const FriendList({
    this.friends = const [],
    this.received = const [],
    this.sent = const [],
    this.blocked = const [],
  });

  factory FriendList.fromJson(Map<String, dynamic> json) {
    List<T> read<T>(String name, T Function(Map<String, dynamic> row) parse) =>
        [
          for (final row in json[name] as List<dynamic>)
            parse(Map<String, dynamic>.from(row as Map)),
        ];

    return FriendList(
      friends: read('friends', Person.fromJson),
      received: read(
        'received',
        (row) => (id: row['id'] as String, from: Person.fromJson(row)),
      ),
      sent: read(
        'sent',
        (row) => (
          id: row['id'] as String,
          userId: row['user_id'] as String,
          username: row['username'] as String,
        ),
      ),
      blocked: read(
        'blocked',
        (row) => (
          userId: row['user_id'] as String,
          username: row['username'] as String,
          displayName: row['display_name'] as String,
        ),
      ),
    );
  }

  final List<Person> friends;
  final List<ReceivedRequest> received;
  final List<SentRequest> sent;
  final List<BlockedUser> blocked;

  bool get isEmpty =>
      friends.isEmpty && received.isEmpty && sent.isEmpty && blocked.isEmpty;

  ReceivedRequest? receivedFrom(String userId) =>
      received.where((r) => r.from.userId == userId).firstOrNull;

  SentRequest? sentTo(String userId) =>
      sent.where((r) => r.userId == userId).firstOrNull;

  Relation relationTo(String userId) {
    if (blocked.any((b) => b.userId == userId)) return Relation.blocked;
    if (friends.any((f) => f.userId == userId)) return Relation.friend;
    if (receivedFrom(userId) != null) return Relation.received;
    if (sentTo(userId) != null) return Relation.sent;
    return Relation.none;
  }
}

/// A friend asks this user to join their board.
@immutable
class BoardInvite {
  const BoardInvite({
    required this.id,
    required this.title,
    required this.type,
    required this.memberCount,
    required this.maxPlayers,
    required this.from,
  });

  factory BoardInvite.fromJson(Map<String, dynamic> json) => BoardInvite(
    id: json['id'] as String,
    title: json['title'] as String,
    type: BoardType.fromName(json['type'] as String?),
    memberCount: (json['member_count'] as num).toInt(),
    maxPlayers: (json['max_players'] as num).toInt(),
    from: Person.fromJson(Map<String, dynamic>.from(json['from'] as Map)),
  );

  final String id;
  final String title;
  final BoardType type;
  final int memberCount;
  final int maxPlayers;
  final Person from;

  bool get isFull => memberCount >= maxPlayers;
}
