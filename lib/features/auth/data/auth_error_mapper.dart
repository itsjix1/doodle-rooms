import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_failure.dart';

/// Maps any error thrown by Supabase, Google sign-in or the network below
/// them to an [AuthFailure]. Unknown errors map to [AuthFailure.unknown].
AuthFailure mapAuthError(Object error) {
  if (error is AuthFailureException) return error.failure;
  if (error is AuthRetryableFetchException) return AuthFailure.network;
  if (error is AuthException) return _mapAuthException(error);
  if (error is GoogleSignInException) return AuthFailure.googleSignInFailed;
  if (error is http.ClientException || error is TimeoutException) {
    return AuthFailure.network;
  }
  if (error is PostgrestException) return _mapPostgrestException(error);
  return AuthFailure.unknown;
}

/// Error codes raised by the account RPCs (complete_profile,
/// delete_incomplete_account, delete_my_account, change_username and
/// set_avatar) as the exception message. See
/// `supabase/migrations/*_google_account_completion.sql`,
/// `*_delete_my_account.sql`, `*_account_editing.sql` and `*_avatars.sql`.
const Map<String, AuthFailure> profileRpcErrorCodes = {
  'not_authenticated': AuthFailure.notSignedIn,
  'profile_already_exists': AuthFailure.profileAlreadyExists,
  'invalid_birth_date': AuthFailure.invalidBirthDate,
  'under_minimum_age': AuthFailure.tooYoung,
  'invalid_username': AuthFailure.invalidUsername,
  'invalid_display_name': AuthFailure.invalidDisplayName,
  'username_taken': AuthFailure.usernameTaken,
  'username_cooldown': AuthFailure.usernameCooldown,
  'avatar_too_large': AuthFailure.avatarTooLarge,
};

AuthFailure _mapPostgrestException(PostgrestException error) {
  final known = profileRpcErrorCodes[error.message];
  if (known != null) return known;
  if (error.code == '429') return AuthFailure.tooManyRequests;
  return AuthFailure.unknown;
}

AuthFailure _mapAuthException(AuthException error) {
  switch (error.code) {
    case 'invalid_credentials':
      return AuthFailure.invalidCredentials;
    case 'email_not_confirmed':
      return AuthFailure.emailNotConfirmed;
    case 'user_already_exists':
    case 'email_exists':
      return AuthFailure.emailAlreadyRegistered;
    case 'weak_password':
      return AuthFailure.weakPassword;
    case 'current_password_invalid':
    case 'current_password_required':
      return AuthFailure.wrongCurrentPassword;
    case 'same_password':
      return AuthFailure.samePassword;
    case 'otp_expired':
      return AuthFailure.invalidOrExpiredCode;
    case 'email_address_invalid':
    case 'validation_failed':
      return AuthFailure.invalidEmail;
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return AuthFailure.tooManyRequests;
    case 'signup_disabled':
    case 'email_provider_disabled':
      return AuthFailure.signUpDisabled;
    case 'provider_disabled':
    case 'bad_oauth_callback':
    case 'bad_oauth_state':
      return AuthFailure.googleSignInFailed;
    case 'unexpected_failure':
      // Raised when the profile trigger rejects the sign-up data.
      return AuthFailure.signUpRejected;
  }
  if (error is AuthWeakPasswordException) return AuthFailure.weakPassword;
  if (error.statusCode == '429') return AuthFailure.tooManyRequests;
  return AuthFailure.unknown;
}
