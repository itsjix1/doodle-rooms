import 'dart:async';

import 'package:doodle_rooms/features/boards/data/board_error_mapper.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/board_messages.dart';
import 'package:doodle_rooms/l10n/app_localizations_ar.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException rpcError(String message) =>
    PostgrestException(message: message, code: 'P0001');

void main() {
  group('mapBoardError', () {
    test('maps every RPC error code', () {
      const expected = {
        'not_authenticated': BoardFailure.notSignedIn,
        'profile_required': BoardFailure.profileRequired,
        'invalid_type': BoardFailure.invalidSettings,
        'invalid_visibility': BoardFailure.invalidSettings,
        'invalid_max_players': BoardFailure.invalidSettings,
        'scrapbook_must_be_private': BoardFailure.invalidSettings,
        'type_not_available': BoardFailure.typeNotAvailable,
        'invalid_title': BoardFailure.invalidTitle,
        'too_many_boards': BoardFailure.tooManyBoards,
        'board_not_found': BoardFailure.boardNotFound,
        'board_full': BoardFailure.boardFull,
        'board_closed': BoardFailure.boardClosed,
        'no_board_available': BoardFailure.noBoardAvailable,
        'not_a_member': BoardFailure.notAMember,
        'not_admin': BoardFailure.notAdmin,
        'member_not_found': BoardFailure.memberNotFound,
        'cannot_remove_self': BoardFailure.cannotRemoveSelf,
        'board_stroke_limit': BoardFailure.strokeLimit,
        'invalid_stroke': BoardFailure.invalidDrawing,
        'too_many_strokes': BoardFailure.invalidDrawing,
        'payload_too_large': BoardFailure.invalidDrawing,
        'stroke_id_conflict': BoardFailure.invalidDrawing,
      };
      expect(boardRpcErrorCodes, expected);
      expected.forEach((code, failure) {
        expect(mapBoardError(rpcError(code)), failure, reason: code);
      });
    });

    test('a malformed board id reads as not found', () {
      expect(
        mapBoardError(
          const PostgrestException(message: 'invalid input', code: '22P02'),
        ),
        BoardFailure.boardNotFound,
      );
    });

    test('an expired session means signed out', () {
      expect(
        mapBoardError(
          const PostgrestException(message: 'JWT', code: 'PGRST301'),
        ),
        BoardFailure.notSignedIn,
      );
      expect(
        mapBoardError(const AuthException('session missing')),
        BoardFailure.notSignedIn,
      );
    });

    test('network problems', () {
      expect(
        mapBoardError(http.ClientException('offline')),
        BoardFailure.network,
      );
      expect(mapBoardError(TimeoutException('slow')), BoardFailure.network);
      expect(
        mapBoardError(AuthRetryableFetchException()),
        BoardFailure.network,
      );
    });

    test('anything else is unknown', () {
      expect(mapBoardError(rpcError('something_new')), BoardFailure.unknown);
      expect(mapBoardError(StateError('boom')), BoardFailure.unknown);
    });

    test('keeps an already mapped failure', () {
      expect(
        mapBoardError(const BoardFailureException(BoardFailure.boardFull)),
        BoardFailure.boardFull,
      );
    });
  });

  test('every failure has a message in both languages', () {
    for (final l10n in [AppLocalizationsAr(), AppLocalizationsEn()]) {
      final messages = {
        for (final failure in BoardFailure.values)
          failure: l10n.boardFailureMessage(failure),
      };
      expect(messages.values, everyElement(isNotEmpty));
    }
    expect(
      AppLocalizationsAr().boardFailureMessage(BoardFailure.boardFull),
      'هذه اللوحة ممتلئة.',
    );
    expect(
      AppLocalizationsEn().boardFailureMessage(BoardFailure.tooManyBoards),
      "You've reached the limit of 10 active boards. Leave one to create a "
      'new one.',
    );
  });

  test('the repository wraps errors in BoardFailureException', () async {
    final client = SupabaseClient(
      'http://localhost:1',
      'key',
      httpClient: _FailingClient(),
    );
    final repository = SupabaseBoardsRepository(client);

    await expectLater(
      repository.joinByCode('ABC234'),
      throwsA(
        isA<BoardFailureException>().having(
          (e) => e.failure,
          'failure',
          BoardFailure.boardFull,
        ),
      ),
    );
    await expectLater(
      repository.myBoards(),
      throwsA(
        isA<BoardFailureException>().having(
          (e) => e.failure,
          'failure',
          BoardFailure.boardFull,
        ),
      ),
    );
  });
}

/// Answers every request like PostgREST does for `raise exception
/// 'board_full'`.
class _FailingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        Stream.value(
          '{"code":"P0001","message":"board_full","details":null,"hint":null}'
              .codeUnits,
        ),
        400,
        request: request,
        headers: {'content-type': 'application/json'},
      );
}
