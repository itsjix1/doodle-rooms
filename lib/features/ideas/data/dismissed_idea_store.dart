import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this device, the last idea each user took off Home.
abstract interface class DismissedIdeaStore {
  /// The day of that idea.
  Future<String?> dismissedDay(String userId);

  Future<void> dismiss(String userId, String day);

  /// Removes what is remembered about [userId] (their account is gone).
  Future<void> forget(String userId);
}

/// Preference key of the day of the idea [userId] dismissed.
String dismissedIdeaKey(String userId) => 'daily_idea_dismissed_$userId';

/// [DismissedIdeaStore] in the shared preferences.
class SharedPrefsDismissedIdeaStore implements DismissedIdeaStore {
  SharedPrefsDismissedIdeaStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> dismissedDay(String userId) =>
      _preferences.getString(dismissedIdeaKey(userId));

  @override
  Future<void> dismiss(String userId, String day) =>
      _preferences.setString(dismissedIdeaKey(userId), day);

  @override
  Future<void> forget(String userId) =>
      _preferences.remove(dismissedIdeaKey(userId));
}
