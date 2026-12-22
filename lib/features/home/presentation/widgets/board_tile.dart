import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/domain/board.dart';
import '../../../boards/presentation/board_messages.dart';
import '../../../boards/presentation/widgets/board_deletion_widgets.dart';

/// Card preview of one of the user's active boards.
class BoardTile extends StatelessWidget {
  const BoardTile({super.key, required this.board, required this.onTap});

  final MyBoard board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final mutedStyle = textTheme.bodySmall?.copyWith(
      color: AppColors.mutedText,
    );
    final details = board.board;

    return Semantics(
      button: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.mdAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    height: 110,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: boardAccentColor(details.id),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          boardTypeIcon(details.type),
                          size: 44,
                          color: AppColors.ink,
                        ),
                        if (details.visibility == BoardVisibility.private)
                          const PositionedDirectional(
                            top: 8,
                            end: 8,
                            child: Icon(
                              Icons.lock_rounded,
                              size: 18,
                              color: AppColors.ink,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        details.title,
                        style: textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.group_outlined,
                            size: 16,
                            color: AppColors.mutedText,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              l10n.boardMembers(board.memberCount),
                              style: mutedStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 16,
                            color: AppColors.mutedText,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              l10n.boardActiveAgo(details.lastActivityAt),
                              style: mutedStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (board.deletionPending) ...[
                        const SizedBox(height: 8),
                        BoardDeletionBadge(voted: board.deletionVoted),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
