import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'locale_store.dart';

/// Locales the app supports. Arabic is the default.
abstract final class AppLocales {
  static const Locale arabic = Locale('ar');
  static const Locale english = Locale('en');
  static const Locale fallback = arabic;

  static const List<Locale> all = [arabic, english];

  /// The locale of [languageCode], or null when the app does not have it.
  static Locale? of(String? languageCode) =>
      all.where((l) => l.languageCode == languageCode).firstOrNull;
}

final localeStoreProvider = Provider<LocaleStore>(
  (ref) => const SharedPrefsLocaleStore(),
);

/// The language chosen on this device before, read in main before the first
/// frame. Null when none was chosen.
final savedLocaleProvider = Provider<Locale?>((ref) => null);

/// Holds the active app locale, and keeps it on this device.
class LocaleNotifier extends Notifier<Locale> {
  bool _chosen = false;

  /// Whether the user chose the language, here or before on this device.
  bool get isChosen => _chosen;

  @override
  Locale build() {
    final saved = ref.watch(savedLocaleProvider);
    _chosen = saved != null;
    return saved ?? AppLocales.fallback;
  }

  void setLocale(Locale locale) {
    _chosen = true;
    state = locale;
    unawaited(ref.read(localeStoreProvider).write(locale.languageCode));
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);
