import 'dart:convert';
import 'dart:ui' show Color;

import 'package:doodle_rooms/features/auth/data/auth_repository.dart';
import 'package:doodle_rooms/features/auth/data/google_auth_client.dart';
import 'package:doodle_rooms/features/auth/domain/account.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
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

class _MemoryStorage extends GotrueAsyncStorage {
  final _items = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _items[key];

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _items[key] = value;

  @override
  Future<void> removeItem({required String key}) async => _items.remove(key);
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
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _MemoryStorage(),
      ),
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

  group('account editing', () {
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    http.Response authError(String code, [int status = 400]) =>
        json({'code': status, 'error_code': code, 'msg': 'raw'}, status);

    Map<String, Object?> user({
      List<String> providers = const ['email'],
      String? newEmail,
    }) => {
      ..._sessionJson()['user']! as Map<String, Object?>,
      'app_metadata': {'provider': providers.first, 'providers': providers},
      'new_email': ?newEmail,
    };

    Map<String, Object?> session() => {..._sessionJson(), 'user': user()};

    Future<void> signIn() async {
      respond = (_) async => json(session());
      await repository.signIn(email: 'layla@example.com', password: 'secret');
      requests.clear();
    }

    Matcher failsWith(AuthFailure failure) => throwsA(
      isA<AuthFailureException>().having((e) => e.failure, 'failure', failure),
    );

    Map<String, dynamic> bodyOf(http.Request request) =>
        jsonDecode(request.body) as Map<String, dynamic>;

    group('fetchAccount', () {
      Future<Account> fetch(Map<String, Object?> user) async {
        await signIn();
        respond = (request) async => request.url.path == '/auth/v1/user'
            ? json(user)
            : json({
                'birth_date': '1995-04-02',
                'username_changed_at': '2026-12-20T10:00:00+00:00',
              });
        return repository.fetchAccount();
      }

      test('of an email account', () async {
        final account = await fetch(user(newEmail: 'new@example.com'));
        expect(account.email, 'layla@example.com');
        expect(account.pendingEmail, 'new@example.com');
        expect(account.hasPassword, isTrue);
        expect(account.birthDate, DateTime(1995, 4, 2));
        expect(account.usernameChangedAt, DateTime.utc(2026, 12, 20, 10));
        // Only the own row.
        expect(requests.last.url.queryParameters['id'], 'eq.google-user');
      });

      test('of a Google account', () async {
        final account = await fetch(user(providers: ['google']));
        expect(account.hasPassword, isFalse);
        expect(account.pendingEmail, isNull);
      });

      test('of an account with both', () async {
        final account = await fetch(user(providers: ['google', 'email']));
        expect(account.hasPassword, isTrue);
      });
    });

    test('updateDisplayName changes the own row, trimmed', () async {
      await signIn();
      respond = (_) async => json({'id': 'google-user'});
      await repository.updateDisplayName('  ليلى ');
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/rest/v1/profiles');
      expect(request.url.queryParameters['id'], 'eq.google-user');
      expect(bodyOf(request), {'display_name': 'ليلى'});
    });

    test('updateDisplayName maps the check of the table', () async {
      await signIn();
      respond = (_) async => json({'code': '23514', 'message': 'check'}, 400);
      await expectLater(
        repository.updateDisplayName('x'),
        failsWith(AuthFailure.invalidDisplayName),
      );
    });

    test('changeUsername sends it normalized and maps the cooldown', () async {
      await repository.changeUsername(' Layla_2 ');
      expect(requests.single.url.path, '/rest/v1/rpc/change_username');
      expect(bodyOf(requests.single), {'p_username': 'layla_2'});

      respond = (_) async => json({
        'code': 'P0001',
        'message': 'username_cooldown',
        'details': '86400',
      }, 400);
      await expectLater(
        repository.changeUsername('layla_3'),
        failsWith(AuthFailure.usernameCooldown),
      );
    });

    test('setAvatar sends each kind', () async {
      await repository.setAvatar(Avatar.none);
      await repository.setAvatar(const Avatar.preset(AvatarPreset.fox));
      await repository.setAvatar(
        Avatar.drawn([
          Stroke(
            id: 'local',
            tool: StrokeTool.pen,
            color: const Color(0xFF1E1E24),
            width: 8,
            points: [1, 2],
          ),
        ]),
      );
      expect(requests.map((r) => r.url.path).toSet(), {
        '/rest/v1/rpc/set_avatar',
      });
      expect(requests.map(bodyOf), [
        {'p_kind': 'none', 'p_preset': null, 'p_strokes': null},
        {'p_kind': 'preset', 'p_preset': 'animal_fox', 'p_strokes': null},
        {
          'p_kind': 'drawn',
          'p_preset': null,
          'p_strokes': [
            {
              'tool': 'pen',
              'color': '#1E1E24',
              'width': 8,
              'points': [1, 2],
            },
          ],
        },
      ]);
    });

    test('setLanguage calls the RPC', () async {
      await repository.setLanguage('en');
      expect(requests.single.url.path, '/rest/v1/rpc/set_language');
      expect(bodyOf(requests.single), {'p_language': 'en'});
    });

    test('an email change needs both codes', () async {
      await signIn();
      respond = (_) async => json(user(newEmail: 'new@example.com'));
      await repository.requestEmailChange(' New@Example.com ');
      expect(requests.last.url.path, '/auth/v1/user');
      expect(bodyOf(requests.last)['email'], 'new@example.com');

      respond = (_) async => json({
        'msg':
            'Confirmation link accepted. Please proceed to confirm link '
            'sent to the other email',
        'code': '200',
      });
      expect(
        await repository.confirmEmailChange(
          address: 'new@example.com',
          code: '123456',
        ),
        isFalse,
      );
      expect(requests.last.url.path, '/auth/v1/verify');
      final body = bodyOf(requests.last);
      expect(body['type'], 'email_change');
      expect(body['email'], 'new@example.com');
      expect(body['token'], '123456');
      expect(repository.currentUserId, 'google-user');

      respond = (_) async => json(session());
      expect(
        await repository.confirmEmailChange(
          address: 'layla@example.com',
          code: '654321',
        ),
        isTrue,
      );
    });

    test('new codes are asked for with the current address', () async {
      respond = (_) async => json(<String, Object>{});
      await repository.resendEmailChangeCodes('layla@example.com');
      expect(requests.single.url.path, '/auth/v1/resend');
      expect(bodyOf(requests.single)['type'], 'email_change');
      expect(bodyOf(requests.single)['email'], 'layla@example.com');
    });

    Future<void> changePassword() => repository.changePassword(
      currentPassword: 'current',
      newPassword: 'a-new-one',
    );

    test('changePassword checks the current one first', () async {
      await signIn();
      respond = (request) async =>
          request.url.path == '/auth/v1/token' ? json(session()) : json(user());
      await changePassword();

      expect(requests.map((r) => '${r.method} ${r.url.path}'), [
        'GET /auth/v1/user',
        'POST /auth/v1/token',
        'PUT /auth/v1/user',
      ]);
      expect(bodyOf(requests[1])['email'], 'layla@example.com');
      expect(bodyOf(requests[1])['password'], 'current');
      expect(bodyOf(requests[2])['password'], 'a-new-one');
      expect(bodyOf(requests[2])['current_password'], 'current');
    });

    test('changePassword stops at a wrong current one', () async {
      await signIn();
      respond = (request) async => request.url.path == '/auth/v1/token'
          ? authError('invalid_credentials')
          : json(user());
      await expectLater(
        changePassword(),
        failsWith(AuthFailure.wrongCurrentPassword),
      );
      expect(requests.where((r) => r.method == 'PUT'), isEmpty);
      // Still signed in.
      expect(repository.currentUserId, 'google-user');
    });
  });
}
