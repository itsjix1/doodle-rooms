import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_failure.dart';

/// Maps any error thrown by Supabase (or the network below it) to an
/// [AuthFailure]. Unknown errors map to [AuthFailure.unknown].
AuthFailure mapAuthError(Object error) {
  if (error is AuthFailureException) return error.failure;
  if (error is AuthRetryableFetchException) return AuthFailure.network;
  if (error is AuthException) return _mapAuthException(error);
  if (error is http.ClientException || error is TimeoutException) {
    return AuthFailure.network;
  }
  if (error is PostgrestException && error.code == '429') {
    return AuthFailure.tooManyRequests;
  }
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
    case 'unexpected_failure':
      // Raised when the profile trigger rejects the sign-up data.
      return AuthFailure.signUpRejected;
  }
  if (error is AuthWeakPasswordException) return AuthFailure.weakPassword;
  if (error.statusCode == '429') return AuthFailure.tooManyRequests;
  return AuthFailure.unknown;
}
