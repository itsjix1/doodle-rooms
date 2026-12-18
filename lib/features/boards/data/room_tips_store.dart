import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this device, which users have seen the first-time room
/// tips.
abstract interface class RoomTipsStore {
  Future<bool> hasSeen(String userId);

  Future<void> markSeen(String userId);

  /// Removes what is remembered about [userId] (their account is gone).
  Future<void> forget(String userId);
}

/// Preference key of [userId]'s "seen the room tips" flag.
String roomTipsKey(String userId) => 'room_tips_seen_$userId';

/// [RoomTipsStore] in the shared preferences.
class SharedPrefsRoomTipsStore implements RoomTipsStore {
  SharedPrefsRoomTipsStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> hasSeen(String userId) async =>
      await _preferences.getBool(roomTipsKey(userId)) ?? false;

  @override
  Future<void> markSeen(String userId) =>
      _preferences.setBool(roomTipsKey(userId), true);

  @override
  Future<void> forget(String userId) =>
      _preferences.remove(roomTipsKey(userId));
}
