import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import '../domain/profile.dart';
import 'auth_error_mapper.dart';

/// Authentication and profile access used by the app.
///
/// Every method throws [AuthFailureException] on failure; callers never see
/// backend-specific errors.
abstract interface class AuthRepository {
  /// Id of the signed-in user, or null when signed out.
  String? get currentUserId;

  /// Emits the signed-in user id (or null) whenever the session changes.
  Stream<String?> userIdChanges();

  /// Creates an account. Returns true when the email still has to be
  /// confirmed with a code, false when the user is already signed in.
  Future<bool> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required DateTime birthDate,
  });

  Future<void> verifySignUpCode({required String email, required String code});

  Future<void> resendSignUpCode(String email);

  Future<void> signIn({required String email, required String password});

  Future<void> sendPasswordResetCode(String email);

  /// Verifies the recovery code. On success the user is signed in and can
  /// call [updatePassword].
  Future<void> verifyPasswordResetCode({
    required String email,
    required String code,
  });

  Future<void> updatePassword(String newPassword);

  Future<void> signOut();

  Future<bool> isUsernameAvailable(String username);

  Future<Profile?> fetchProfile(String userId);
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  @override
  String? get currentUserId => _auth.currentSession?.user.id;

  @override
  Stream<String?> userIdChanges() =>
      _auth.onAuthStateChange.map((state) => state.session?.user.id);

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required DateTime birthDate,
  }) async {
    final normalizedUsername = normalizeUsername(username);
    try {
      final response = await _auth.signUp(
        email: normalizeEmail(email),
        password: password,
        data: {
          'username': normalizedUsername,
          'display_name': normalizeDisplayName(displayName),
          'birth_date': formatIsoDate(birthDate),
        },
      );
      // With email confirmation on, an already registered email returns an
      // obfuscated user without identities instead of an error.
      final identities = response.user?.identities;
      if (response.session == null &&
          identities != null &&
          identities.isEmpty) {
        throw const AuthFailureException(AuthFailure.emailAlreadyRegistered);
      }
      return response.session == null;
    } catch (error) {
      final failure = mapAuthError(error);
      if (failure == AuthFailure.signUpRejected) {
        // The most likely cause is a username taken in the meantime.
        final available = await _isUsernameAvailableOrNull(normalizedUsername);
        if (available == false) {
          throw AuthFailureException(AuthFailure.usernameTaken, error);
        }
      }
      throw AuthFailureException(failure, error);
    }
  }

  @override
  Future<void> verifySignUpCode({
    required String email,
    required String code,
  }) => _guard(
    () => _auth.verifyOTP(
      email: normalizeEmail(email),
      token: code,
      type: OtpType.signup,
    ),
  );

  @override
  Future<void> resendSignUpCode(String email) => _guard(
    () => _auth.resend(email: normalizeEmail(email), type: OtpType.signup),
  );

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithPassword(
          email: normalizeEmail(email),
          password: password,
        ),
      );

  @override
  Future<void> sendPasswordResetCode(String email) =>
      _guard(() => _auth.resetPasswordForEmail(normalizeEmail(email)));

  @override
  Future<void> verifyPasswordResetCode({
    required String email,
    required String code,
  }) => _guard(
    () => _auth.verifyOTP(
      email: normalizeEmail(email),
      token: code,
      type: OtpType.recovery,
    ),
  );

  @override
  Future<void> updatePassword(String newPassword) =>
      _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  @override
  Future<bool> isUsernameAvailable(String username) => _guard(() async {
    final result = await _client.rpc<bool>(
      'is_username_available',
      params: {'name': normalizeUsername(username)},
    );
    return result;
  });

  @override
  Future<Profile?> fetchProfile(String userId) => _guard(() async {
    final row = await _client
        .from('profiles')
        .select(Profile.columns)
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  });

  Future<bool?> _isUsernameAvailableOrNull(String username) async {
    try {
      return await isUsernameAvailable(username);
    } catch (_) {
      return null;
    }
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthFailureException {
      rethrow;
    } catch (error) {
      throw AuthFailureException(mapAuthError(error), error);
    }
  }
}
