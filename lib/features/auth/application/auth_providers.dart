import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../data/auth_repository.dart';
import '../data/google_auth_client.dart';
import '../domain/account.dart';
import '../domain/profile.dart';
import '../domain/profile_status.dart';

export '../domain/profile_status.dart';

/// The Supabase client. Only valid after `Supabase.initialize` in main.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// One instance for the whole app: google_sign_in may only be initialized
/// once per process, so this provider must not depend on anything that
/// could rebuild it.
final googleAuthClientProvider = Provider<GoogleAuthClient>(
  (ref) => NativeGoogleAuthClient(serverClientId: Env.googleWebClientId.trim()),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(googleAuthClientProvider),
  ),
);

/// Id of the signed-in user, or null when signed out. Updates on every
/// auth state change (sign-in, sign-out, token refresh failure).
class AuthUserIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    final repository = ref.watch(authRepositoryProvider);
    final subscription = repository.userIdChanges().listen((userId) {
      if (userId != state) state = userId;
    });
    ref.onDispose(subscription.cancel);
    return repository.currentUserId;
  }
}

final authUserIdProvider = NotifierProvider<AuthUserIdNotifier, String?>(
  AuthUserIdNotifier.new,
);

final isSignedInProvider = Provider<bool>(
  (ref) => ref.watch(authUserIdProvider) != null,
);

/// Profile of the signed-in user; null when signed out.
final currentProfileProvider = FutureProvider<Profile?>((ref) {
  final userId = ref.watch(authUserIdProvider);
  if (userId == null) return null;
  return ref.watch(authRepositoryProvider).fetchProfile(userId);
});

/// What the account screens show besides the profile. Read again each time
/// they are opened; null when signed out.
final accountProvider = FutureProvider.autoDispose<Account?>((ref) {
  if (ref.watch(authUserIdProvider) == null) return null;
  return ref.watch(authRepositoryProvider).fetchAccount();
});

/// [ProfileStatus] of the current user. Guests never trigger a fetch.
final profileStatusProvider = Provider<ProfileStatus>((ref) {
  if (!ref.watch(isSignedInProvider)) return ProfileStatus.signedOut;
  final profile = ref.watch(currentProfileProvider);
  if (profile.isLoading) return ProfileStatus.loading;
  if (profile.hasError) return ProfileStatus.unknown;
  return profile.value == null ? ProfileStatus.missing : ProfileStatus.complete;
});

/// True between verifying a password recovery code (which signs the user in)
/// and saving the new password. While true, the router keeps the user on the
/// reset password screen instead of sending them home.
class PasswordRecoveryNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;

  void finish() => state = false;
}

final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryNotifier, bool>(
      PasswordRecoveryNotifier.new,
    );
