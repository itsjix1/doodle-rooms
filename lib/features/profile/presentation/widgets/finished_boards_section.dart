import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/application/boards_providers.dart';
import '../../../boards/domain/board.dart';
import '../../../boards/presentation/board_messages.dart';

/// The signed-in user's finished boards, newest first, a page at a time.
/// Opening one shows its drawing read-only.
class FinishedBoardsSection extends ConsumerWidget {
  const FinishedBoardsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final boards = ref.watch(finishedBoardsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.finishedBoardsTitle, style: textTheme.titleLarge),
        ),
        const SizedBox(height: 12),
        switch (boards) {
          AsyncValue(value: final FinishedBoards page) =>
            page.boards.isEmpty
                ? _Message(
                    icon: Icons.emoji_events_outlined,
                    text: l10n.finishedBoardsEmpty,
                  )
                : _BoardList(page: page),
          AsyncValue(error: final Object error) => _Message(
            icon: Icons.cloud_off_rounded,
            text:
                '${l10n.finishedBoardsError} '
                '${l10n.boardFailureMessage(boardFailureOf(error))}',
            action: TextButton(
              onPressed: () => ref.invalidate(finishedBoardsProvider),
              child: Text(l10n.retry),
            ),
          ),
          _ => Semantics(
            label: l10n.finishedBoardsLoading,
            container: true,
            child: Column(
              children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  Container(
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(alpha: 0.6),
                      borderRadius: AppRadius.mdAll,
                      border: Border.all(color: AppColors.outline),
                    ),
                  ),
                ],
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _BoardList extends ConsumerWidget {
  const _BoardList({required this.page});

  final FinishedBoards page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < page.boards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          FinishedBoardTile(
            board: page.boards[i],
            onTap: () =>
                context.push(AppRoutes.boardPath(page.boards[i].board.id)),
          ),
        ],
        if (page.hasMore) ...[
          const SizedBox(height: 6),
          Center(
            child: page.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                : TextButton(
                    style: TextButton.styleFrom(foregroundColor: AppColors.ink),
                    onPressed: () =>
                        ref.read(finishedBoardsProvider.notifier).loadMore(),
                    child: Text(
                      page.moreFailed ? l10n.retry : l10n.finishedBoardsMore,
                    ),
                  ),
          ),
        ],
      ],
    );
  }
}

/// One finished board: its colour and type, title and finish date.
class FinishedBoardTile extends StatelessWidget {
  const FinishedBoardTile({
    super.key,
    required this.board,
    required this.onTap,
  });

  final MyBoard board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final details = board.board;
    final finishedAt = details.finishedAt;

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
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: boardAccentColor(details.id),
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Icon(
                      boardTypeIcon(details.type),
                      size: 24,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        details.title,
                        style: textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (finishedAt != null)
                            l10n.finishedOn(finishedAt.toLocal()),
                          l10n.boardMembers(board.memberCount),
                        ].join(' · '),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.mutedText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: AppColors.teal,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.mustard,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 22, color: AppColors.ink),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
