import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';
import '../domain/profile.dart';

/// The Supabase client. Only valid after `Supabase.initialize` in main.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)),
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
