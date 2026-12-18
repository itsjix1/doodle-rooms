import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import '../domain/profile.dart';
import 'auth_error_mapper.dart';
import 'google_auth_client.dart';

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

  /// Signs in with the native Google account picker. Returns false when the
  /// user cancels, which is not an error. A first-time Google user has no
  /// profile yet and must call [completeProfile].
  Future<bool> signInWithGoogle();

  Future<void> sendPasswordResetCode(String email);

  /// Verifies the recovery code. On success the user is signed in and can
  /// call [updatePassword].
  Future<void> verifyPasswordResetCode({
    required String email,
    required String code,
  });

  Future<void> updatePassword(String newPassword);

  /// Signs out of Supabase and of Google, so the Google account picker
  /// shows again next time.
  Future<void> signOut();

  Future<bool> isUsernameAvailable(String username);

  Future<Profile?> fetchProfile(String userId);

  /// Display name to suggest when completing the profile, taken from the
  /// signed-in user's Google account. Null when unknown.
  String? get suggestedDisplayName;

  /// Creates the profile of a signed-in user who has none (Google sign-in).
  Future<void> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
  });

  /// Deletes the signed-in account if it has no profile yet, so nothing is
  /// kept about a user who cannot complete it (under the minimum age).
  /// Does not sign out; call [signOut] afterwards.
  Future<void> deleteIncompleteAccount();

  /// Deletes the signed-in account and its profile. Boards shared with
  /// others are handed over to them; boards without other members are
  /// deleted. Fails with [AuthFailure.notSignedIn] when the account no
  /// longer exists. Does not sign out; call [signOut] afterwards.
  Future<void> deleteMyAccount();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, this._google);

  final SupabaseClient _client;
  final GoogleAuthClient _google;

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
  Future<bool> signInWithGoogle() async {
    final GoogleIdCredential? credential;
    try {
      credential = await _google.signIn();
    } catch (error) {
      throw AuthFailureException(_googleFailure(error), error);
    }
    if (credential == null) return false;

    try {
      await _auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: credential.idToken,
        accessToken: credential.accessToken,
        nonce: credential.rawNonce,
      );
    } catch (error) {
      throw AuthFailureException(_googleFailure(error), error);
    }
    return true;
  }

  /// Keeps connection problems recognisable; anything else is reported as
  /// a Google sign-in failure.
  static AuthFailure _googleFailure(Object error) {
    final failure = mapAuthError(error);
    return switch (failure) {
      AuthFailure.network || AuthFailure.tooManyRequests => failure,
      _ => AuthFailure.googleSignInFailed,
    };
  }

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
  Future<void> signOut() async {
    try {
      // Clears the local session first, even when the request fails.
      await _guard(_auth.signOut);
    } finally {
      await _signOutOfGoogle();
    }
  }

  Future<void> _signOutOfGoogle() async {
    try {
      await _google.signOut();
    } catch (_) {
      // Not signed in with Google, or the device has no Google services.
    }
  }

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

  @override
  String? get suggestedDisplayName {
    final metadata = _auth.currentUser?.userMetadata;
    if (metadata == null) return null;
    for (final key in const ['full_name', 'name']) {
      final value = metadata[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  @override
  Future<void> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
  }) => _guard(
    () => _client.rpc<dynamic>(
      'complete_profile',
      params: {
        'p_username': normalizeUsername(username),
        'p_display_name': normalizeDisplayName(displayName),
        'p_birth_date': formatIsoDate(birthDate),
      },
    ),
  );

  @override
  Future<void> deleteIncompleteAccount() =>
      _guard(() => _client.rpc<dynamic>('delete_incomplete_account'));

  @override
  Future<void> deleteMyAccount() =>
      _guard(() => _client.rpc<dynamic>('delete_my_account'));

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
