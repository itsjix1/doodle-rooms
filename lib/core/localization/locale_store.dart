import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this device, the language the user chose.
abstract interface class LocaleStore {
  /// The language code, or null when none was chosen (or it cannot be read).
  Future<String?> read();

  Future<void> write(String languageCode);
}

const String kLocaleKey = 'app_language';

/// [LocaleStore] in the shared preferences.
class SharedPrefsLocaleStore implements LocaleStore {
  const SharedPrefsLocaleStore();

  @override
  Future<String?> read() async {
    try {
      return await SharedPreferencesAsync().getString(kLocaleKey);
    } catch (error) {
      debugPrint('Reading the language failed: $error');
      return null;
    }
  }

  @override
  Future<void> write(String languageCode) async {
    try {
      await SharedPreferencesAsync().setString(kLocaleKey, languageCode);
    } catch (error) {
      // It still applies until the app is closed.
      debugPrint('Saving the language failed: $error');
    }
  }
}
