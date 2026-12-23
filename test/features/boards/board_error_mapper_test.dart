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
        'too_many_attempts': BoardFailure.tooManyAttempts,
        'not_a_member': BoardFailure.notAMember,
        'board_still_live': BoardFailure.boardStillLive,
        'deletion_confirm_alone': BoardFailure.deletionConfirmAlone,
        'deletion_pending': BoardFailure.deletionPending,
        'deletion_cooldown': BoardFailure.deletionCooldown,
        'deletion_not_pending': BoardFailure.deletionNotPending,
        'not_admin': BoardFailure.notAdmin,
        'member_not_found': BoardFailure.memberNotFound,
        'cannot_remove_self': BoardFailure.cannotRemoveSelf,
        'board_stroke_limit': BoardFailure.strokeLimit,
        'invalid_stroke': BoardFailure.invalidDrawing,
        'too_many_strokes': BoardFailure.invalidDrawing,
        'payload_too_large': BoardFailure.invalidDrawing,
        'stroke_id_conflict': BoardFailure.invalidDrawing,
        'brush_locked': BoardFailure.brushLocked,
        'board_item_limit': BoardFailure.itemLimit,
        'board_image_limit': BoardFailure.imageLimit,
        'invalid_item': BoardFailure.invalidItem,
        'items_not_available': BoardFailure.invalidItem,
        'item_id_conflict': BoardFailure.invalidItem,
        'item_deleted': BoardFailure.itemGone,
        'item_not_found': BoardFailure.itemGone,
        'not_item_author': BoardFailure.notItemAuthor,
        'media_missing': BoardFailure.uploadRefused,
        'invalid_round_mode': BoardFailure.invalidSettings,
        'invalid_round_minutes': BoardFailure.invalidSettings,
        'invalid_mood': BoardFailure.invalidSettings,
        'invalid_badge': BoardFailure.invalidSettings,
        'not_a_challenge': BoardFailure.invalidSettings,
        'own_ideas_private_only': BoardFailure.invalidSettings,
        'badge_own_drawing': BoardFailure.invalidSettings,
        'round_not_picking': BoardFailure.roundMoved,
        'round_not_drawing': BoardFailure.roundMoved,
        'round_not_over': BoardFailure.roundMoved,
        'badges_not_open': BoardFailure.roundMoved,
        'candidate_not_found': BoardFailure.roundMoved,
        'drawing_not_found': BoardFailure.roundMoved,
        'round_time_over': BoardFailure.roundTimeOver,
        'round_limit': BoardFailure.roundLimit,
        'candidate_limit': BoardFailure.candidateLimit,
        'no_candidates': BoardFailure.noPromptAvailable,
        'no_prompt_available': BoardFailure.noPromptAvailable,
        'invalid_idea': BoardFailure.invalidIdea,
        'not_enough_members': BoardFailure.notEnoughMembers,
        'extension_not_available': BoardFailure.extensionNotAvailable,
        'badge_already_given': BoardFailure.badgeAlreadyGiven,
        'scrapbook_not_publishable': BoardFailure.notPublishable,
        'work_not_found': BoardFailure.notPublishable,
        'not_your_drawing': BoardFailure.notPublishable,
        'work_not_finished': BoardFailure.workNotFinished,
        'empty_work': BoardFailure.emptyWork,
        'already_published': BoardFailure.alreadyPublished,
        'work_withdrawn': BoardFailure.workWithdrawn,
        'publish_limit': BoardFailure.publishLimit,
        'publish_banned': BoardFailure.publishBanned,
        'post_not_found': BoardFailure.postNotFound,
        'not_credited': BoardFailure.notCredited,
        'not_publisher': BoardFailure.titleNotAvailable,
        'post_not_published': BoardFailure.titleNotAvailable,
        'title_already_set': BoardFailure.titleNotAvailable,
        'title_cleared': BoardFailure.titleNotAvailable,
        'invalid_reaction': BoardFailure.invalidSettings,
        'invalid_report_reason': BoardFailure.invalidSettings,
        'invalid_feed': BoardFailure.invalidSettings,
        'own_post': BoardFailure.ownPost,
        'already_reported': BoardFailure.alreadyReported,
        'report_limit': BoardFailure.reportLimit,
        'invalid_reward_kind': BoardFailure.invalidSettings,
        'reward_not_found': BoardFailure.invalidSettings,
        'reward_locked': BoardFailure.rewardLocked,
        'achievement_locked': BoardFailure.rewardLocked,
        'showcase_limit': BoardFailure.showcaseLimit,
        'showcase_not_visible': BoardFailure.memberNotFound,
        'idea_not_available': BoardFailure.ideaNotAvailable,
        'event_over': BoardFailure.eventOver,
        'event_not_found': BoardFailure.eventOver,
        'user_unavailable': BoardFailure.userUnavailable,
        'too_many_lookups': BoardFailure.tooManyLookups,
        'too_many_searches': BoardFailure.tooManySearches,
        'request_limit': BoardFailure.requestLimit,
        'cannot_add_self': BoardFailure.cannotAddSelf,
        'already_friends': BoardFailure.alreadyFriends,
        'user_blocked': BoardFailure.userBlocked,
        'friend_limit': BoardFailure.friendLimit,
        'friend_limit_other': BoardFailure.friendLimitOther,
        'request_not_found': BoardFailure.requestNotFound,
        'not_friends': BoardFailure.notFriends,
        'invite_private_only': BoardFailure.invalidSettings,
        'already_member': BoardFailure.alreadyMember,
        'removed_by_admin': BoardFailure.removedByAdmin,
        'invite_not_found': BoardFailure.inviteNotFound,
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

  test('reads how long to wait from the errors about limits only', () {
    Duration? waitOf(String message, Object? details) => boardRetryAfter(
      PostgrestException(message: message, code: 'P0001', details: details),
    );
    expect(waitOf('too_many_attempts', '431'), const Duration(seconds: 431));
    expect(waitOf('report_limit', '60'), const Duration(minutes: 1));
    expect(waitOf('too_many_lookups', '90'), const Duration(seconds: 90));
    expect(waitOf('too_many_searches', '40'), const Duration(seconds: 40));
    expect(waitOf('request_limit', '3600'), const Duration(hours: 1));
    expect(waitOf('deletion_cooldown', '86400'), const Duration(days: 1));
    expect(waitOf('too_many_attempts', null), isNull);
    expect(waitOf('too_many_attempts', 'soon'), isNull);
    expect(waitOf('board_full', '431'), isNull);
    expect(boardRetryAfter(StateError('boom')), isNull);
  });

  test('too many attempts says how long to wait, in both languages', () {
    String ar(Duration? wait) => AppLocalizationsAr().boardFailureMessage(
      BoardFailure.tooManyAttempts,
      retryAfter: wait,
    );
    String en(Duration? wait) => AppLocalizationsEn().boardFailureMessage(
      BoardFailure.tooManyAttempts,
      retryAfter: wait,
    );
    expect(
      en(const Duration(seconds: 431)),
      'Too many failed attempts. Try again in 8 minutes.',
    );
    expect(
      en(const Duration(seconds: 5)),
      'Too many failed attempts. Try again in 1 minute.',
    );
    expect(
      ar(const Duration(seconds: 431)),
      'محاولات كثيرة غير ناجحة. حاول مرة أخرى بعد 8 دقائق.',
    );
    expect(ar(const Duration(seconds: 60)), contains('بعد دقيقة واحدة.'));
    expect(ar(const Duration(seconds: 61)), contains('بعد دقيقتين.'));
    // The server did not say: the whole window.
    expect(en(null), contains('10 minutes'));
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
