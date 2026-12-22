import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../avatar/presentation/avatar_view.dart';
import '../../domain/board.dart';
import '../../domain/board_deletion.dart';

/// Badge of a board in a list while its members vote on deleting it.
class BoardDeletionBadge extends StatelessWidget {
  const BoardDeletionBadge({super.key, required this.voted});

  /// The user has said yes already, and waits for the others.
  final bool voted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final foreground = voted ? AppColors.ink : AppColors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: voted ? AppColors.mustard : AppColors.error,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              voted ? Icons.hourglass_top_rounded : Icons.how_to_vote_rounded,
              size: 14,
              color: foreground,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                voted ? l10n.deletionBadgePending : l10n.deletionBadgeVote,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Over the content of a room while its members vote on deleting the board:
/// who asked, who said yes, and the buttons to answer. It can be folded to
/// one line, to draw on.
class BoardDeletionBanner extends StatefulWidget {
  const BoardDeletionBanner({
    super.key,
    required this.request,
    required this.members,
    required this.userId,
    required this.busy,
    required this.onVote,
  });

  final BoardDeletionRequest request;
  final List<BoardMember> members;
  final String userId;

  /// An answer is on its way.
  final bool busy;

  /// Called with true for yes. A no cancels the request.
  final ValueChanged<bool> onVote;

  @override
  State<BoardDeletionBanner> createState() => _BoardDeletionBannerState();
}

class _BoardDeletionBannerState extends State<BoardDeletionBanner> {
  bool _folded = false;

  @override
  void didUpdateWidget(BoardDeletionBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another request is a new question.
    if (oldWidget.request.id != widget.request.id) _folded = false;
  }

  String _title(AppLocalizations l10n) {
    final startedBy = widget.request.startedBy;
    if (startedBy == widget.userId) return l10n.deletionBannerTitleMine;
    final starter = widget.members
        .where((m) => m.userId == startedBy)
        .firstOrNull;
    return starter == null
        ? l10n.deletionBannerTitleUnknown
        : l10n.deletionBannerTitle(starter.displayName.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final request = widget.request;
    final members = widget.members;
    final voted = request.votes.contains(widget.userId);
    final left = request.expiresAt.difference(DateTime.now());

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: AppColors.error),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _title(l10n),
                        style: textTheme.titleSmall,
                        maxLines: _folded ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _folded
                        ? l10n.deletionBannerExpand
                        : l10n.deletionBannerCollapse,
                    onPressed: () => setState(() => _folded = !_folded),
                    icon: Icon(
                      _folded
                          ? Icons.expand_more_rounded
                          : Icons.expand_less_rounded,
                    ),
                  ),
                ],
              ),
              if (!_folded)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.deletionProgress(
                          members
                              .where((m) => request.votes.contains(m.userId))
                              .length,
                          members.length,
                          (left.inMinutes / Duration.minutesPerDay)
                              .ceil()
                              .clamp(1, kBoardDeletionDays),
                        ),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          for (final member in members)
                            _Voter(
                              member: member,
                              agreed: request.votes.contains(member.userId),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: widget.busy
                                  ? null
                                  : () => widget.onVote(false),
                              child: Text(
                                voted ? l10n.deletionCancel : l10n.deletionNo,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          if (!voted) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.error,
                                  foregroundColor: AppColors.white,
                                ),
                                onPressed: widget.busy
                                    ? null
                                    : () => widget.onVote(true),
                                child: Text(
                                  l10n.deletionYes,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A member's picture and name, and whether they agreed.
class _Voter extends StatelessWidget {
  const _Voter({required this.member, required this.agreed});

  final BoardMember member;
  final bool agreed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = member.displayName.trim();
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: agreed
          ? l10n.deletionAgreedLabel(name)
          : l10n.deletionWaitingLabel(name),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AvatarView(
            avatar: member.avatar,
            color: member.avatarColor,
            name: name,
            size: 24,
            frame: member.frame,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(
              name,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            agreed ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded,
            size: 16,
            color: agreed ? AppColors.error : AppColors.mutedText,
          ),
        ],
      ),
    );
  }
}
