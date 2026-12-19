import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/features/voice/data/voice_token_repository.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('kick', () {
    late List<Object?> bodies;

    SupabaseVoiceTokenRepository answering(int status, Object body) {
      bodies = [];
      return SupabaseVoiceTokenRepository(
        SupabaseClient(
          'http://localhost:1',
          'key',
          httpClient: MockClient((request) async {
            expect(request.url.path, endsWith('/voice-token'));
            bodies.add(jsonDecode(request.body));
            return Response(
              jsonEncode(body),
              status,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      );
    }

    Matcher fails(VoiceFailure failure) => throwsA(
      isA<VoiceFailureException>().having((e) => e.failure, 'failure', failure),
    );

    test('asks the function to take the user out', () async {
      await answering(200, {
        'removed': true,
      }).kick(boardId: 'board-1', userId: 'u2');
      expect(bodies, [
        {'action': 'kick', 'board_id': 'board-1', 'user_id': 'u2'},
      ]);
    });

    test('fails when the function refuses', () async {
      await expectLater(
        answering(429, {
          'error': 'rate_limited',
        }).kick(boardId: 'board-1', userId: 'u2'),
        fails(VoiceFailure.rateLimited),
      );
    });

    test('a function that only knows tokens did not kick', () async {
      await expectLater(
        answering(200, {
          'token': 'abc',
          'url': 'wss://voice.example',
        }).kick(boardId: 'board-1', userId: 'u2'),
        fails(VoiceFailure.unknown),
      );
    });
  });

  group('voiceFailureOf maps the function errors', () {
    FunctionException http(int status, Object? details) =>
        FunctionsHttpException(status: status, details: details);

    test('error codes of the function', () {
      final cases = {
        'not_authenticated': VoiceFailure.notAuthenticated,
        'profile_required': VoiceFailure.notAuthenticated,
        'not_a_member': VoiceFailure.notAMember,
        'board_closed': VoiceFailure.boardClosed,
        'voice_not_available': VoiceFailure.voiceNotAvailable,
        'rate_limited': VoiceFailure.rateLimited,
        'invalid_request': VoiceFailure.unknown,
        'server_error': VoiceFailure.unknown,
        'something_new': VoiceFailure.unknown,
      };
      cases.forEach((code, failure) {
        expect(
          voiceFailureOf(http(403, {'error': code})),
          failure,
          reason: code,
        );
      });
    });

    test('a 401 without a code (the gateway) is not authenticated', () {
      expect(
        voiceFailureOf(http(401, 'Invalid JWT')),
        VoiceFailure.notAuthenticated,
      );
      expect(voiceFailureOf(http(502, null)), VoiceFailure.unknown);
    });

    test('no response is a network failure', () {
      expect(
        voiceFailureOf(const FunctionsFetchException(details: 'offline')),
        VoiceFailure.network,
      );
      expect(voiceFailureOf(const SocketException('x')), VoiceFailure.network);
      expect(voiceFailureOf(TimeoutException('x')), VoiceFailure.network);
      expect(voiceFailureOf(ClientException('x')), VoiceFailure.network);
    });

    test('anything else is unknown; known failures pass through', () {
      expect(voiceFailureOf(StateError('x')), VoiceFailure.unknown);
      expect(
        voiceFailureOf(const VoiceFailureException(VoiceFailure.rateLimited)),
        VoiceFailure.rateLimited,
      );
    });
  });

  group('credentialsFrom', () {
    test('reads the token and url', () {
      final credentials = credentialsFrom({
        'token': 'abc',
        'url': 'wss://voice.example',
      });
      expect(credentials.token, 'abc');
      expect(credentials.url, 'wss://voice.example');
    });

    test('rejects a malformed answer', () {
      for (final data in [
        null,
        'oops',
        {'token': 'abc'},
        {'token': '', 'url': 'wss://x'},
        {'token': 1, 'url': 'wss://x'},
      ]) {
        expect(
          () => credentialsFrom(data),
          throwsA(
            isA<VoiceFailureException>().having(
              (e) => e.failure,
              'failure',
              VoiceFailure.unknown,
            ),
          ),
          reason: '$data',
        );
      }
    });
  });
}
