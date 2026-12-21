import 'package:doodle_rooms/core/localization/locale_store.dart';

/// [LocaleStore] in memory.
class MemoryLocaleStore implements LocaleStore {
  String? language;

  @override
  Future<String?> read() async => language;

  @override
  Future<void> write(String languageCode) async => language = languageCode;
}
