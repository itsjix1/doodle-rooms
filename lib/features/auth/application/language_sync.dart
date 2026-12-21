import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/locale_provider.dart';
import '../domain/profile.dart';
import 'auth_providers.dart';

/// Keeps the language on the profile, so that it follows the user to a new
/// device. The app watches it once.
///
/// - A language chosen while signed in is saved on the profile.
/// - Without a choice on this device, that of the profile is taken over.
/// - A choice made before signing in is saved on a profile that has none; it
///   never replaces one, so two devices do not fight over it.
final languageSyncProvider = Provider<void>((ref) {
  Future<void> save(String languageCode) async {
    try {
      await ref.read(authRepositoryProvider).setLanguage(languageCode);
    } catch (_) {
      // This device remembers it anyway; the profile gets the next choice.
    }
  }

  // The language that came from the profile needs no saving there.
  String? adopted;

  ref
    ..listen(localeProvider, (_, locale) {
      final code = locale.languageCode;
      if (code == adopted) {
        adopted = null;
        return;
      }
      if (ref.read(profileStatusProvider) == ProfileStatus.complete) {
        save(code);
      }
    })
    ..listen<AsyncValue<Profile?>>(currentProfileProvider, (previous, next) {
      final profile = next.value;
      if (next.isLoading || profile == null) return;
      // Only when they sign in (or the app starts), not on every refresh.
      if (previous?.value?.id == profile.id) return;
      final notifier = ref.read(localeProvider.notifier);
      final current = ref.read(localeProvider);
      final saved = AppLocales.of(profile.language);
      if (saved == null) {
        if (notifier.isChosen) save(current.languageCode);
      } else if (!notifier.isChosen) {
        if (saved != current) adopted = saved.languageCode;
        notifier.setLocale(saved);
      }
    });
});
