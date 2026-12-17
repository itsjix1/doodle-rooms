import 'dart:async';

import 'package:doodle_rooms/features/auth/data/auth_error_mapper.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
