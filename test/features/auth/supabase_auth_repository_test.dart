import 'dart:convert';

import 'package:doodle_rooms/features/auth/data/auth_repository.dart';
import 'package:doodle_rooms/features/auth/data/google_auth_client.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeGoogle implements GoogleAuthClient {
  GoogleIdCredential? credential;
  Object? signInError;
  Object? signOutError;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<GoogleIdCredential?> signIn() async {
    signInCalls++;
    if (signInError != null) throw signInError!;
    return credential;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
  }
}

/// An unsigned JWT that expires in an hour; gotrue only decodes it.
String _fakeJwt(String userId) {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': userId, 'exp': exp, 'role': 'authenticated'})}.sig';
}

Map<String, Object?> _sessionJson() => {
  'access_token': _fakeJwt('google-user'),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh',
  'user': {
    'id': 'google-user',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'layla@example.com',
    'app_metadata': {
      'provider': 'google',
      'providers': ['google'],
    },
    'user_metadata': {'full_name': '  Layla Ahmed  ', 'name': 'Layla'},
    'created_at': '2026-12-18T00:00:00Z',
  },
};

void main() {
  late _FakeGoogle google;
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request request) respond;
  late SupabaseAuthRepository repository;

  setUp(() {
    google = _FakeGoogle();
    requests = [];
    respond = (_) async => http.Response('', 204);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final response = await respond(request);
        // The clients read the request back from the response.
        return http.Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    repository = SupabaseAuthRepository(client, google);
  });

  group('signInWithGoogle', () {
    test('cancelling the account picker is silent', () async {
      google.credential = null;

      expect(await repository.signInWithGoogle(), isFalse);
      expect(requests, isEmpty);
      expect(repository.currentUserId, isNull);
    });

    test(
      'sends the ID token, access token and raw nonce to Supabase',
      () async {
        google.credential = const GoogleIdCredential(
          idToken: 'id-token',
          accessToken: 'access-token',
          rawNonce: 'raw-nonce',
        );
        respond = (_) async => http.Response(jsonEncode(_sessionJson()), 200);

        expect(await repository.signInWithGoogle(), isTrue);

        final request = requests.single;
        expect(request.url.path, '/auth/v1/token');
        expect(request.url.queryParameters['grant_type'], 'id_token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['provider'], 'google');
        expect(body['id_token'], 'id-token');
        expect(body['access_token'], 'access-token');
        expect(body['nonce'], 'raw-nonce');

        expect(repository.currentUserId, 'google-user');
        expect(repository.suggestedDisplayName, 'Layla Ahmed');
      },
    );

    test('Google errors become googleSignInFailed', () async {
      google.signInError = const GoogleSignInException(
        code: GoogleSignInExceptionCode.providerConfigurationError,
      );

      await expectLater(
        repository.signInWithGoogle(),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.googleSignInFailed,
          ),
        ),
      );
    });

    test('a rejected token becomes googleSignInFailed', () async {
      google.credential = const GoogleIdCredential(
        idToken: 'id-token',
        rawNonce: 'wrong',
      );
      respond = (_) async => http.Response(
        jsonEncode({
          'code': 400,
          'error_code': 'validation_failed',
          'msg': 'Nonces mismatch',
        }),
        400,
      );

      await expectLater(
        repository.signInWithGoogle(),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.googleSignInFailed,
          ),
        ),
      );
      expect(repository.currentUserId, isNull);
    });

    test('a network failure stays a network failure', () async {
      google.credential = const GoogleIdCredential(
        idToken: 'id-token',
        rawNonce: 'raw',
      );
      respond = (_) async => throw http.ClientException('offline');

      await expectLater(
        repository.signInWithGoogle(),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.network,
          ),
        ),
      );
    });
  });

  group('signOut', () {
    Future<void> signInWithGoogle() async {
      google.credential = const GoogleIdCredential(
        idToken: 'id-token',
        rawNonce: 'raw',
      );
      respond = (_) async => http.Response(jsonEncode(_sessionJson()), 200);
      await repository.signInWithGoogle();
      requests.clear();
      respond = (_) async => http.Response('', 204);
    }

    test('also signs out of Google', () async {
      await signInWithGoogle();

      await repository.signOut();

      expect(repository.currentUserId, isNull);
      expect(requests.single.url.path, '/auth/v1/logout');
      expect(google.signOutCalls, 1);
    });

    test('signs out of Google even when the server is unreachable', () async {
      await signInWithGoogle();
      respond = (_) async => throw http.ClientException('offline');

      await expectLater(repository.signOut(), throwsA(isA<Exception>()));

      expect(repository.currentUserId, isNull);
      expect(google.signOutCalls, 1);
    });

    test('ignores Google sign-out errors', () async {
      google.signOutError = Exception('no Google services');

      await repository.signOut();

      expect(google.signOutCalls, 1);
    });
  });

  group('account RPCs', () {
    http.Response rpcError(String code) => http.Response(
      jsonEncode({
        'code': 'P0001',
        'details': null,
        'hint': null,
        'message': code,
      }),
      400,
      headers: {'content-type': 'application/json'},
    );

    Future<void> complete() => repository.completeProfile(
      username: '  Layla_A ',
      displayName: ' ليلى ',
      birthDate: DateTime(1995, 4, 2),
    );

    test('completeProfile sends normalized values', () async {
      await complete();

      final request = requests.single;
      expect(request.url.path, '/rest/v1/rpc/complete_profile');
      expect(jsonDecode(request.body), {
        'p_username': 'layla_a',
        'p_display_name': 'ليلى',
        'p_birth_date': '1995-04-02',
      });
    });

    test('completeProfile maps every error code', () async {
      const expected = {
        'username_taken': AuthFailure.usernameTaken,
        'invalid_username': AuthFailure.invalidUsername,
        'invalid_display_name': AuthFailure.invalidDisplayName,
        'invalid_birth_date': AuthFailure.invalidBirthDate,
        'under_minimum_age': AuthFailure.tooYoung,
        'profile_already_exists': AuthFailure.profileAlreadyExists,
        'not_authenticated': AuthFailure.notSignedIn,
        'something_else': AuthFailure.unknown,
      };
      for (final MapEntry(key: code, value: failure) in expected.entries) {
        respond = (_) async => rpcError(code);
        await expectLater(
          complete(),
          throwsA(
            isA<AuthFailureException>().having(
              (e) => e.failure,
              'failure',
              failure,
            ),
          ),
          reason: code,
        );
      }
    });

    test('deleteIncompleteAccount calls the RPC', () async {
      await repository.deleteIncompleteAccount();

      expect(
        requests.single.url.path,
        '/rest/v1/rpc/delete_incomplete_account',
      );
    });

    test('deleteIncompleteAccount refuses a completed account', () async {
      respond = (_) async => rpcError('profile_already_exists');

      await expectLater(
        repository.deleteIncompleteAccount(),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.profileAlreadyExists,
          ),
        ),
      );
    });

    test('deleteMyAccount calls the RPC', () async {
      await repository.deleteMyAccount();

      expect(requests.single.url.path, '/rest/v1/rpc/delete_my_account');
    });

    test('deleteMyAccount maps its errors', () async {
      final responses = <AuthFailure, Future<http.Response> Function()>{
        AuthFailure.notSignedIn: () async => rpcError('not_authenticated'),
        AuthFailure.network: () async => throw http.ClientException('offline'),
        // Statement timeout and deadlock: nothing was deleted.
        AuthFailure.unknown: () async => http.Response(
          jsonEncode({'code': '57014', 'message': 'canceling statement'}),
          500,
          headers: {'content-type': 'application/json'},
        ),
      };
      for (final MapEntry(key: failure, value: response) in responses.entries) {
        respond = (_) => response();
        await expectLater(
          repository.deleteMyAccount(),
          throwsA(
            isA<AuthFailureException>().having(
              (e) => e.failure,
              'failure',
              failure,
            ),
          ),
          reason: '$failure',
        );
      }
    });
  });
}
