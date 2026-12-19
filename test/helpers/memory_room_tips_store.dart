import 'package:doodle_rooms/features/boards/data/room_tips_store.dart';

/// [RoomTipsStore] in memory. With [seenByEveryone], every user has
/// already seen the tips (the default in [pumpApp], so that rooms open
/// without them).
class MemoryRoomTipsStore implements RoomTipsStore {
  MemoryRoomTipsStore({this.seenByEveryone = false});

  final bool seenByEveryone;
  final Set<String> seen = {};

  /// Users who have seen the tips of a challenge.
  final Set<String> seenChallenge = {};

  Set<String> _of(RoomTips tips) => switch (tips) {
    RoomTips.room => seen,
    RoomTips.challenge => seenChallenge,
  };

  @override
  Future<bool> hasSeen(String userId, RoomTips tips) async =>
      seenByEveryone || _of(tips).contains(userId);

  @override
  Future<void> markSeen(String userId, RoomTips tips) async =>
      _of(tips).add(userId);

  @override
  Future<void> forget(String userId) async {
    seen.remove(userId);
    seenChallenge.remove(userId);
  }
}
