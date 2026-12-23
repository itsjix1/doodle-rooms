import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../challenge/domain/challenge.dart'
    show kIdeaMaxLength, kMaxChallengeCandidates, kMaxChallengeRounds;
import '../../community/domain/post.dart'
    show kPublishLimitPerDay, kReportLimitPerDay;
import '../../friends/domain/friends.dart'
    show kFriendRequestsPerDay, kLookupWindow, kMaxFriends;
import '../../progress/domain/progress.dart' show kMaxShowcase;
import '../../scrapbook/domain/board_item.dart'
    show kMaxBoardImages, kMaxBoardItems;
import '../domain/board.dart';
import '../domain/board_failure.dart';

/// Most active boards a user may own; matches the database limit.
const int kMaxActiveBoards = 10;

/// How long joining by code stays blocked after too many failed attempts;
/// matches the database window. Used when the server did not say how long.
const Duration kJoinAttemptWindow = Duration(minutes: 10);

/// Localized text for boards.
extension BoardMessages on AppLocalizations {
  /// [retryAfter] is how long to wait, for the failures about a limit.
  String boardFailureMessage(BoardFailure failure, {Duration? retryAfter}) =>
      switch (failure) {
        BoardFailure.notSignedIn => authErrorNotSignedIn,
        BoardFailure.profileRequired => boardErrorProfileRequired,
        BoardFailure.invalidTitle => boardErrorInvalidTitle,
        BoardFailure.invalidSettings => boardErrorInvalidSettings,
        BoardFailure.typeNotAvailable => boardErrorTypeNotAvailable,
        BoardFailure.tooManyBoards => boardErrorTooManyBoards(kMaxActiveBoards),
        BoardFailure.boardNotFound => boardErrorNotFound,
        BoardFailure.boardFull => boardErrorFull,
        BoardFailure.boardClosed => boardErrorClosed,
        BoardFailure.noBoardAvailable => quickMatchEmptyTitle,
        BoardFailure.tooManyAttempts => boardErrorTooManyAttempts(
          // Rounded up: trying again when the time is over must work.
          ((retryAfter ?? kJoinAttemptWindow).inSeconds / 60).ceil(),
        ),
        BoardFailure.notAMember => boardErrorNotAMember,
        BoardFailure.boardDeleted => roomDeletedTitle,
        BoardFailure.boardStillLive => boardErrorStillLive,
        BoardFailure.deletionConfirmAlone => deleteBoardAloneTitle,
        BoardFailure.deletionPending => boardErrorDeletionPending,
        BoardFailure.deletionCooldown => boardErrorDeletionCooldown(
          _hours(retryAfter),
        ),
        BoardFailure.deletionNotPending => boardErrorDeletionNotPending,
        BoardFailure.notAdmin => boardErrorNotAdmin,
        BoardFailure.memberNotFound => boardErrorMemberNotFound,
        BoardFailure.cannotRemoveSelf => boardErrorCannotRemoveSelf,
        BoardFailure.strokeLimit => boardErrorStrokeLimit,
        BoardFailure.invalidDrawing => boardErrorInvalidDrawing,
        BoardFailure.brushLocked => boardErrorBrushLocked,
        BoardFailure.itemLimit => boardErrorItemLimit(kMaxBoardItems),
        BoardFailure.imageLimit => boardErrorImageLimit(kMaxBoardImages),
        BoardFailure.invalidItem => boardErrorInvalidItem,
        BoardFailure.itemGone => boardErrorItemGone,
        BoardFailure.notItemAuthor => boardErrorNotItemAuthor,
        BoardFailure.uploadRefused => boardErrorUploadRefused,
        BoardFailure.roundMoved => boardErrorRoundMoved,
        BoardFailure.roundTimeOver => boardErrorRoundTimeOver,
        BoardFailure.candidateLimit => challengeIdeasFull(
          kMaxChallengeCandidates,
        ),
        BoardFailure.noPromptAvailable => boardErrorNoPrompt,
        BoardFailure.invalidIdea => boardErrorInvalidIdea(kIdeaMaxLength),
        BoardFailure.notEnoughMembers => challengeNeedsMembers,
        BoardFailure.extensionNotAvailable => boardErrorExtension,
        BoardFailure.badgeAlreadyGiven => boardErrorBadgeGiven,
        BoardFailure.roundLimit => challengeLastRound(kMaxChallengeRounds),
        BoardFailure.notPublishable => communityErrorNotPublishable,
        BoardFailure.workNotFinished => communityErrorNotFinished,
        BoardFailure.emptyWork => communityErrorEmpty,
        BoardFailure.alreadyPublished => communityErrorAlreadyPublished,
        BoardFailure.workWithdrawn => communityErrorWithdrawn,
        BoardFailure.publishLimit => communityErrorPublishLimit(
          kPublishLimitPerDay,
          _hours(retryAfter),
        ),
        BoardFailure.publishBanned => communityErrorBanned,
        BoardFailure.postNotFound => communityErrorNotFound,
        BoardFailure.notCredited => communityErrorNotCredited,
        BoardFailure.titleNotAvailable => communityErrorTitle,
        BoardFailure.ownPost => communityErrorOwnPost,
        BoardFailure.alreadyReported => communityErrorAlreadyReported,
        BoardFailure.reportLimit => communityErrorReportLimit(
          kReportLimitPerDay,
          _hours(retryAfter),
        ),
        BoardFailure.rewardLocked => rewardErrorLocked,
        BoardFailure.showcaseLimit => showcaseFull(kMaxShowcase),
        BoardFailure.ideaNotAvailable => ideaErrorNotAvailable,
        BoardFailure.eventOver => eventErrorOver,
        BoardFailure.userUnavailable => friendErrorUnavailable,
        BoardFailure.tooManyLookups => friendErrorLookups(
          ((retryAfter ?? kLookupWindow).inSeconds / 60).ceil(),
        ),
        // The limit of a minute, or that of a day.
        BoardFailure.tooManySearches
            when retryAfter != null && retryAfter > const Duration(hours: 1) =>
          friendErrorSearchesDay(_hours(retryAfter)),
        BoardFailure.tooManySearches => friendErrorSearches(
          ((retryAfter?.inSeconds ?? 1) / 60).ceil(),
        ),
        BoardFailure.requestLimit => friendErrorRequestLimit(
          kFriendRequestsPerDay,
          _hours(retryAfter),
        ),
        BoardFailure.cannotAddSelf => friendErrorSelf,
        BoardFailure.alreadyFriends => friendErrorAlready,
        BoardFailure.userBlocked => friendErrorBlocked,
        BoardFailure.friendLimit => friendErrorLimit(kMaxFriends),
        BoardFailure.friendLimitOther => friendErrorLimitOther,
        BoardFailure.requestNotFound => friendErrorRequestGone,
        BoardFailure.notFriends => friendErrorNotFriends,
        BoardFailure.alreadyMember => inviteErrorMember,
        BoardFailure.removedByAdmin => inviteErrorRemoved,
        BoardFailure.inviteNotFound => inviteErrorGone,
        BoardFailure.network => authErrorNetwork,
        BoardFailure.unknown => authErrorUnknown,
      };

  /// Rounded up, at least one. These limits are per day.
  static int _hours(Duration? retryAfter) =>
      ((retryAfter ?? const Duration(days: 1)).inMinutes / 60).ceil().clamp(
        1,
        24,
      );

  String boardTypeName(BoardType type) => switch (type) {
    BoardType.free => boardTypeFree,
    BoardType.scrapbook => boardTypeScrapbook,
    BoardType.challenge => boardTypeChallenge,
  };

  String boardTypeDescription(BoardType type) => switch (type) {
    BoardType.free => boardTypeFreeDescription,
    BoardType.scrapbook => boardTypeScrapbookDescription,
    BoardType.challenge => boardTypeChallengeDescription,
  };

  String visibilityName(BoardVisibility visibility) => switch (visibility) {
    BoardVisibility.private => visibilityPrivate,
    BoardVisibility.public => visibilityPublic,
  };

  /// "Active 5 minutes ago" for a board's last activity.
  String boardActiveAgo(DateTime lastActivityAt, {DateTime? now}) {
    final elapsed = (now ?? DateTime.now()).difference(lastActivityAt);
    if (elapsed.inMinutes < 1) return boardActiveJustNow;
    if (elapsed.inHours < 1) return boardActiveMinutesAgo(elapsed.inMinutes);
    if (elapsed.inDays < 1) return boardActiveHoursAgo(elapsed.inHours);
    return boardActiveDaysAgo(elapsed.inDays);
  }
}

/// Error for anything caught from the boards repository.
BoardFailure boardFailureOf(Object error) =>
    error is BoardFailureException ? error.failure : BoardFailure.unknown;

IconData boardTypeIcon(BoardType type) => switch (type) {
  BoardType.free => Icons.gesture_rounded,
  BoardType.scrapbook => Icons.auto_stories_rounded,
  BoardType.challenge => Icons.emoji_events_rounded,
};

/// A stable accent colour for a board, so each tile keeps its colour.
Color boardAccentColor(String boardId) {
  const palette = [
    AppColors.lavender,
    AppColors.mustard,
    AppColors.pink,
    AppColors.orange,
    AppColors.lavenderDark,
  ];
  final hash = boardId.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
  return palette[hash % palette.length];
}
