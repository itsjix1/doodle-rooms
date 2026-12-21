import 'dart:async';

import 'package:doodle_rooms/features/auth/data/auth_error_mapper.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  AuthFailure map(String code, {String status = '400'}) =>
      mapAuthError(AuthApiException('raw', statusCode: status, code: code));

  test('maps Supabase auth error codes', () {
    expect(map('invalid_credentials'), AuthFailure.invalidCredentials);
    expect(map('email_not_confirmed'), AuthFailure.emailNotConfirmed);
    expect(map('user_already_exists'), AuthFailure.emailAlreadyRegistered);
    expect(map('weak_password'), AuthFailure.weakPassword);
    expect(map('same_password'), AuthFailure.samePassword);
    expect(map('email_exists'), AuthFailure.emailAlreadyRegistered);
    expect(map('current_password_invalid'), AuthFailure.wrongCurrentPassword);
    expect(map('current_password_required'), AuthFailure.wrongCurrentPassword);
    expect(map('otp_expired', status: '403'), AuthFailure.invalidOrExpiredCode);
    expect(map('over_email_send_rate_limit'), AuthFailure.tooManyRequests);
    expect(
      map('unexpected_failure', status: '500'),
      AuthFailure.signUpRejected,
    );
    expect(map('signup_disabled'), AuthFailure.signUpDisabled);
  });

  test('falls back on status code and unknown', () {
    expect(map('something_new', status: '429'), AuthFailure.tooManyRequests);
    expect(map('something_new'), AuthFailure.unknown);
    expect(mapAuthError(StateError('x')), AuthFailure.unknown);
  });

  test('maps network failures', () {
    expect(mapAuthError(AuthRetryableFetchException()), AuthFailure.network);
    expect(mapAuthError(http.ClientException('offline')), AuthFailure.network);
    expect(mapAuthError(TimeoutException('slow')), AuthFailure.network);
  });

  test('keeps an existing failure', () {
    expect(
      mapAuthError(const AuthFailureException(AuthFailure.usernameTaken)),
      AuthFailure.usernameTaken,
    );
  });

  test('maps account RPC error codes', () {
    AuthFailure rpc(String message) =>
        mapAuthError(PostgrestException(message: message, code: 'P0001'));

    expect(rpc('username_taken'), AuthFailure.usernameTaken);
    expect(rpc('invalid_username'), AuthFailure.invalidUsername);
    expect(rpc('invalid_display_name'), AuthFailure.invalidDisplayName);
    expect(rpc('invalid_birth_date'), AuthFailure.invalidBirthDate);
    expect(rpc('under_minimum_age'), AuthFailure.tooYoung);
    expect(rpc('profile_already_exists'), AuthFailure.profileAlreadyExists);
    expect(rpc('not_authenticated'), AuthFailure.notSignedIn);
    expect(rpc('invalid_avatar_color'), AuthFailure.unknown);
    expect(rpc('username_cooldown'), AuthFailure.usernameCooldown);
    expect(rpc('avatar_too_large'), AuthFailure.avatarTooLarge);
    expect(
      mapAuthError(const PostgrestException(message: 'slow', code: '429')),
      AuthFailure.tooManyRequests,
    );
  });

  test('maps Google sign-in errors', () {
    for (final code in GoogleSignInExceptionCode.values) {
      expect(
        mapAuthError(GoogleSignInException(code: code)),
        AuthFailure.googleSignInFailed,
        reason: code.name,
      );
    }
    expect(map('provider_disabled'), AuthFailure.googleSignInFailed);
  });
}
