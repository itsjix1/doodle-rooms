import 'package:doodle_rooms/features/boards/data/room_tips_store.dart';

/// [RoomTipsStore] in memory. With [seenByEveryone], every user has
/// already seen the tips (the default in [pumpApp], so that rooms open
/// without them).
class MemoryRoomTipsStore implements RoomTipsStore {
  MemoryRoomTipsStore({this.seenByEveryone = false});

  final bool seenByEveryone;
  final Set<String> seen = {};

  @override
  Future<bool> hasSeen(String userId) async =>
      seenByEveryone || seen.contains(userId);

  @override
  Future<void> markSeen(String userId) async => seen.add(userId);

  @override
  Future<void> forget(String userId) async => seen.remove(userId);
}
