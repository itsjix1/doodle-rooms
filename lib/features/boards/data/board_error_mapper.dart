import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/board_failure.dart';

/// Error codes raised by the board and stroke RPCs as the exception
/// message. See `supabase/migrations/*_create_boards.sql` and
/// `*_create_board_strokes.sql`, `*_join_attempt_limit.sql`,
/// `*_board_items.sql` and `*_challenge_*.sql`.
const Map<String, BoardFailure> boardRpcErrorCodes = {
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
  'not_admin': BoardFailure.notAdmin,
  'member_not_found': BoardFailure.memberNotFound,
  'cannot_remove_self': BoardFailure.cannotRemoveSelf,
  'board_stroke_limit': BoardFailure.strokeLimit,
  'invalid_stroke': BoardFailure.invalidDrawing,
  'too_many_strokes': BoardFailure.invalidDrawing,
  'payload_too_large': BoardFailure.invalidDrawing,
  'stroke_id_conflict': BoardFailure.invalidDrawing,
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
};

/// Maps any error thrown while talking to the board RPCs to a
/// [BoardFailure]. Unknown errors map to [BoardFailure.unknown].
BoardFailure mapBoardError(Object error) {
  if (error is BoardFailureException) return error.failure;
  if (error is PostgrestException) {
    final known = boardRpcErrorCodes[error.message];
    if (known != null) return known;
    // invalid_text_representation: a board id that is not a UUID.
    if (error.code == '22P02') return BoardFailure.boardNotFound;
    // PostgREST rejects an expired or invalid session with these.
    if (error.code == 'PGRST301' || error.code == 'PGRST303') {
      return BoardFailure.notSignedIn;
    }
    return BoardFailure.unknown;
  }
  if (error is AuthRetryableFetchException) return BoardFailure.network;
  if (error is AuthException) return BoardFailure.notSignedIn;
  if (error is http.ClientException || error is TimeoutException) {
    return BoardFailure.network;
  }
  return BoardFailure.unknown;
}

/// How long the server asks to wait: `too_many_attempts` carries the
/// seconds as its detail. Null for any other error.
Duration? boardRetryAfter(Object error) {
  if (error is! PostgrestException) return null;
  if (boardRpcErrorCodes[error.message] != BoardFailure.tooManyAttempts) {
    return null;
  }
  final seconds = int.tryParse('${error.details}');
  return seconds == null || seconds < 1 ? null : Duration(seconds: seconds);
}
