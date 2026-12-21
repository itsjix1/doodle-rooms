import 'package:flutter/foundation.dart';

import 'board.dart';

/// Who is on a board, and which of them are in its room right now.
///
/// A member is in the room (shown normally), on the board but not in the
/// room (shown greyed), or gone from the board (not shown at all).
@immutable
class RoomPeople {
  const RoomPeople({required this.members, required this.online});

  static const RoomPeople empty = RoomPeople(members: [], online: null);

  final List<BoardMember> members;

  /// User ids in the room now; null when that is not known (a finished
  /// board, or before the room is open).
  final Set<String>? online;

  BoardMember? memberOf(String userId) =>
      members.where((m) => m.userId == userId).firstOrNull;

  /// True in the room, false on the board but away, null when not known.
  bool? isInRoom(String userId) => online?.contains(userId);

  @override
  bool operator ==(Object other) =>
      other is RoomPeople &&
      listEquals(other.members, members) &&
      setEquals(other.online, online);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(members),
    online == null ? null : Object.hashAllUnordered(online!),
  );
}
