import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../progress/presentation/progress_messages.dart';
import '../domain/post.dart';

/// Localized text for the community.
extension CommunityMessages on AppLocalizations {
  String postKindName(PostKind kind) => switch (kind) {
    PostKind.board => communityKindBoard,
    PostKind.team => communityKindTeam,
    PostKind.versus => communityKindVersus,
  };

  String postStatusName(PostStatus status) => switch (status) {
    PostStatus.published => communityStatusPublished,
    PostStatus.hidden => communityStatusHidden,
    PostStatus.removed => communityStatusRemoved,
    PostStatus.withdrawn => communityStatusWithdrawn,
  };

  String reactionName(PostReaction reaction) => switch (reaction) {
    PostReaction.love => reactionLove,
    PostReaction.creative => reactionCreative,
    PostReaction.funny => reactionFunny,
    PostReaction.cute => reactionCute,
  };

  String reportReasonName(ReportReason reason) => switch (reason) {
    ReportReason.inappropriate => reportInappropriate,
    ReportReason.hateful => reportHateful,
    ReportReason.personalInfo => reportPersonalInfo,
    ReportReason.spam => reportSpam,
    ReportReason.other => reportOther,
  };

  /// "Sara, 2 other artists": the names that are shown, then how many others.
  String artistsOf(Post post) {
    final names = [for (final credit in post.credits) ?credit.name];
    final others = post.credits.length - names.length;
    return [
      ...names,
      if (others > 0) communityOtherArtists(others),
    ].join(communityArtistSeparator);
  }

  /// The titles the artists wear who show their name; null when nobody does.
  /// With several names, says whose each is.
  String? titlesOf(Post post) {
    final named = [
      for (final credit in post.credits)
        if (credit.name != null) credit,
    ];
    final titles = [
      for (final credit in named)
        if (wornTitle(credit.title) case final title?)
          named.length == 1 ? title : titleAfterName(credit.name!, title),
    ];
    return titles.isEmpty ? null : titles.join(communityArtistSeparator);
  }

  String communityFailureMessage(BoardFailureException error) =>
      boardFailureMessage(error.failure, retryAfter: error.retryAfter);
}

IconData postKindIcon(PostKind kind) => switch (kind) {
  PostKind.board => Icons.gesture_rounded,
  PostKind.team => Icons.groups_rounded,
  PostKind.versus => Icons.compare_rounded,
};

Color postStatusColor(PostStatus status) => switch (status) {
  PostStatus.published => AppColors.teal,
  PostStatus.hidden => AppColors.mustard,
  PostStatus.removed || PostStatus.withdrawn => AppColors.outline,
};

/// Replaces the message on screen with [text].
void showCommunityMessage(
  ScaffoldMessengerState messenger,
  String text, {
  SnackBarAction? action,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    // With an action it would stay until dismissed otherwise.
    SnackBar(content: Text(text), action: action, persist: false),
  );
