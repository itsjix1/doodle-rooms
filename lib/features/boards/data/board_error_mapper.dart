import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/board_failure.dart';

/// Error codes raised by the board and stroke RPCs as the exception
/// message. See `supabase/migrations/*_create_boards.sql` and
/// `*_create_board_strokes.sql`, `*_join_attempt_limit.sql`,
/// `*_board_items.sql`, `*_challenge_*.sql`, `*_community_*.sql`,
/// `*_board_deletion.sql`, `*_hide_boards.sql`, `*_brushes.sql`,
/// `*_achievements_rewards.sql`, `*_daily_idea.sql`, `*_weekly_events.sql`,
/// `*_friends.sql`, `*_board_invites.sql` and `*_friend_search.sql`.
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
  'board_still_live': BoardFailure.boardStillLive,
  'deletion_confirm_alone': BoardFailure.deletionConfirmAlone,
  'deletion_pending': BoardFailure.deletionPending,
  'deletion_cooldown': BoardFailure.deletionCooldown,
  'deletion_not_pending': BoardFailure.deletionNotPending,
  'not_admin': BoardFailure.notAdmin,
  'member_not_found': BoardFailure.memberNotFound,
  'cannot_remove_self': BoardFailure.cannotRemoveSelf,
  'board_stroke_limit': BoardFailure.strokeLimit,
  'brush_locked': BoardFailure.brushLocked,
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

/// How long the server asks to wait: the errors about limits carry the
/// seconds as their detail. Null for any other error.
Duration? boardRetryAfter(Object error) {
  if (error is! PostgrestException) return null;
  if (!const {
    BoardFailure.tooManyAttempts,
    BoardFailure.deletionCooldown,
    BoardFailure.publishLimit,
    BoardFailure.publishBanned,
    BoardFailure.reportLimit,
    BoardFailure.tooManyLookups,
    BoardFailure.tooManySearches,
    BoardFailure.requestLimit,
  }.contains(boardRpcErrorCodes[error.message])) {
    return null;
  }
  final seconds = int.tryParse('${error.details}');
  return seconds == null || seconds < 1 ? null : Duration(seconds: seconds);
}
