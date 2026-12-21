import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/auth/application/language_sync.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/memory_locale_store.dart';

void main() {
  late FakeAuthRepository repository;
  late MemoryLocaleStore store;

  /// The app after it started, with [saved] chosen on this device before and
  /// [onProfile] on the profile of the signed-in user.
  Future<ProviderContainer> start({
    Locale? saved,
    String? onProfile,
    bool signedIn = true,
  }) async {
    repository = FakeAuthRepository(
      signedInUserId: signedIn ? 'user-1' : null,
      profile: Profile(
        id: 'user-1',
        username: 'sara',
        displayName: 'Sara',
        avatarColor: AppColors.lavender,
        language: onProfile,
      ),
    );
    store = MemoryLocaleStore()..language = saved?.languageCode;
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repository),
        localeStoreProvider.overrideWithValue(store),
        savedLocaleProvider.overrideWithValue(saved),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(languageSyncProvider, (_, _) {})
      ..listen(profileStatusProvider, (_, _) {});
    await container.read(currentProfileProvider.future);
    await pumpEventQueue();
    return container;
  }

  test('is Arabic until one is chosen', () async {
    final container = await start(signedIn: false);
    expect(container.read(localeProvider), AppLocales.arabic);
    expect(store.language, isNull);
  });

  test('a choice stays on the device, and on the profile', () async {
    final container = await start();
    container.read(localeProvider.notifier).setLocale(AppLocales.english);
    await pumpEventQueue();
    expect(store.language, 'en');
    expect(repository.accountCalls, ['language en']);
  });

  test('a guest\'s choice stays on the device', () async {
    final container = await start(signedIn: false);
    container.read(localeProvider.notifier).setLocale(AppLocales.english);
    await pumpEventQueue();
    expect(store.language, 'en');
    expect(repository.accountCalls, isEmpty);
  });

  test('a new device takes over the language of the profile', () async {
    final container = await start(onProfile: 'en');
    expect(container.read(localeProvider), AppLocales.english);
    expect(store.language, 'en');
    // It came from there.
    expect(repository.accountCalls, isEmpty);

    container.read(localeProvider.notifier).setLocale(AppLocales.arabic);
    await pumpEventQueue();
    expect(repository.accountCalls, ['language ar']);
  });

  test('the choice on this device wins', () async {
    final container = await start(saved: AppLocales.arabic, onProfile: 'en');
    expect(container.read(localeProvider), AppLocales.arabic);
    expect(repository.accountCalls, isEmpty);
  });

  test('a profile without a language gets that of the device', () async {
    await start(saved: AppLocales.english);
    expect(repository.accountCalls, ['language en']);
  });

  test('only languages of the app count', () async {
    final container = await start(onProfile: 'fr');
    expect(container.read(localeProvider), AppLocales.arabic);
    expect(AppLocales.of('fr'), isNull);
    expect(AppLocales.of(null), isNull);
  });
}
