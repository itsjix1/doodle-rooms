import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Locales the app supports. Arabic is the default.
abstract final class AppLocales {
  static const Locale arabic = Locale('ar');
  static const Locale english = Locale('en');
  static const Locale fallback = arabic;
}

/// Holds the active app locale. Kept in memory only for now.
class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() => AppLocales.fallback;

  void setLocale(Locale locale) => state = locale;
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);
