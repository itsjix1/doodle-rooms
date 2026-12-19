import 'package:shared_preferences/shared_preferences.dart';

/// The first-time tips of a room: those of a canvas, and those of a
/// challenge.
enum RoomTips { room, challenge }

/// Remembers, on this device, which users have seen the first-time room
/// tips.
abstract interface class RoomTipsStore {
  Future<bool> hasSeen(String userId, RoomTips tips);

  Future<void> markSeen(String userId, RoomTips tips);

  /// Removes what is remembered about [userId] (their account is gone).
  Future<void> forget(String userId);
}

/// Preference key of [userId]'s "seen these tips" flag.
String roomTipsKey(String userId, [RoomTips tips = RoomTips.room]) =>
    switch (tips) {
      RoomTips.room => 'room_tips_seen_$userId',
      RoomTips.challenge => 'challenge_tips_seen_$userId',
    };

/// [RoomTipsStore] in the shared preferences.
class SharedPrefsRoomTipsStore implements RoomTipsStore {
  SharedPrefsRoomTipsStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> hasSeen(String userId, RoomTips tips) async =>
      await _preferences.getBool(roomTipsKey(userId, tips)) ?? false;

  @override
  Future<void> markSeen(String userId, RoomTips tips) =>
      _preferences.setBool(roomTipsKey(userId, tips), true);

  @override
  Future<void> forget(String userId) async {
    for (final tips in RoomTips.values) {
      await _preferences.remove(roomTipsKey(userId, tips));
    }
  }
}
