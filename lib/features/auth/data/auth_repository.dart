import 'package:supabase_flutter/supabase_flutter.dart';

import '../../avatar/domain/avatar.dart';
import '../../avatar/domain/avatar_drawing.dart';
import '../domain/account.dart';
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

  /// How the signed-in user signs in, and the private part of their profile.
  Future<Account> fetchAccount();

  Future<void> updateDisplayName(String displayName);

  /// Fails with [AuthFailure.usernameCooldown] when the last change was less
  /// than [kUsernameCooldown] ago.
  Future<void> changeUsername(String username);

  Future<void> setAvatar(Avatar avatar);

  /// Remembers the language on the profile, for the user's other devices.
  Future<void> setLanguage(String languageCode);

  /// Whether others may find the user by searching their name.
  Future<void> setDiscoverable(bool discoverable);

  /// Asks to change the email to [newEmail]. The old address stays until the
  /// codes sent to both addresses are confirmed with [confirmEmailChange].
  Future<void> requestEmailChange(String newEmail);

  /// Sends new codes for the change that is waiting. The earlier ones, and a
  /// confirmation already given with one of them, do not count any more.
  Future<void> resendEmailChangeCodes(String currentEmail);

  /// Confirms the code that was sent to [address], the old or the new one.
  /// Returns true when the email is changed, false when the code of the other
  /// address is still needed.
  Future<bool> confirmEmailChange({
    required String address,
    required String code,
  });

  /// Fails with [AuthFailure.wrongCurrentPassword] when [currentPassword] is
  /// not the password of the account.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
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
  Future<Account> fetchAccount() => _guard(() async {
    // From the server: the session on this device may not know yet that an
    // email change was asked for, or confirmed, somewhere else.
    final user = await _fetchUser();
    final row = await _client
        .from('profiles')
        .select('birth_date, username_changed_at')
        .eq('id', user.id)
        .single();
    final pending = user.newEmail;
    return Account(
      email: user.email ?? '',
      pendingEmail: pending == null || pending.isEmpty ? null : pending,
      hasPassword: _signsInWithEmail(user),
      birthDate: DateTime.parse(row['birth_date'] as String),
      usernameChangedAt: switch (row['username_changed_at']) {
        final String at => DateTime.parse(at),
        _ => null,
      },
    );
  });

  Future<User> _fetchUser() async {
    final user = (await _auth.getUser()).user;
    if (user == null) throw const AuthFailureException(AuthFailure.notSignedIn);
    return user;
  }

  /// False for accounts that only sign in with Google.
  static bool _signsInWithEmail(User user) =>
      switch (user.appMetadata['providers']) {
        final List<dynamic> providers => providers.contains('email'),
        _ => user.appMetadata['provider'] == 'email',
      };

  String get _requireUserId =>
      currentUserId ??
      (throw const AuthFailureException(AuthFailure.notSignedIn));

  @override
  Future<void> updateDisplayName(String displayName) => _guard(() async {
    try {
      await _client
          .from('profiles')
          .update({'display_name': normalizeDisplayName(displayName)})
          .eq('id', _requireUserId)
          .select('id')
          .single();
    } on PostgrestException catch (error) {
      // The check of the table.
      if (error.code == '23514') {
        throw AuthFailureException(AuthFailure.invalidDisplayName, error);
      }
      rethrow;
    }
  });

  @override
  Future<void> changeUsername(String username) => _guard(
    () => _client.rpc<dynamic>(
      'change_username',
      params: {'p_username': normalizeUsername(username)},
    ),
  );

  @override
  Future<void> setAvatar(Avatar avatar) => _guard(
    () => _client.rpc<dynamic>(
      'set_avatar',
      params: {
        'p_kind': avatar.kind.name,
        'p_preset': avatar.preset?.id,
        'p_strokes': avatar.kind == AvatarKind.drawn
            ? avatarStrokesToJson(avatar.strokes)
            : null,
      },
    ),
  );

  @override
  Future<void> setLanguage(String languageCode) => _guard(
    () => _client.rpc<dynamic>(
      'set_language',
      params: {'p_language': languageCode},
    ),
  );

  @override
  Future<void> setDiscoverable(bool discoverable) => _guard(
    () => _client.rpc<dynamic>(
      'set_discoverable',
      params: {'p_discoverable': discoverable},
    ),
  );

  @override
  Future<void> requestEmailChange(String newEmail) => _guard(
    () => _auth.updateUser(UserAttributes(email: normalizeEmail(newEmail))),
  );

  @override
  Future<void> resendEmailChangeCodes(String currentEmail) => _guard(
    // The server finds the change by the address the account has now.
    () => _auth.resend(
      email: normalizeEmail(currentEmail),
      type: OtpType.emailChange,
    ),
  );

  @override
  Future<bool> confirmEmailChange({
    required String address,
    required String code,
  }) => _guard(() async {
    final response = await _auth.verifyOTP(
      email: normalizeEmail(address),
      token: code,
      type: OtpType.emailChange,
    );
    // The first of the two codes is accepted without a session.
    return response.session != null;
  });

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _guard(() async {
    final email = (await _fetchUser()).email;
    // Checked by signing in: the server only looks at currentPassword below
    // when the project is set to require it, and ignores it otherwise. The
    // new session also counts as a recent sign-in, which the server may ask
    // for before changing a password.
    try {
      await _auth.signInWithPassword(email: email, password: currentPassword);
    } on AuthException catch (error) {
      if (error.code == 'invalid_credentials') {
        throw AuthFailureException(AuthFailure.wrongCurrentPassword, error);
      }
      rethrow;
    }
    await _auth.updateUser(
      UserAttributes(password: newPassword, currentPassword: currentPassword),
    );
  });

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
