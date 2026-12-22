import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/application/boards_providers.dart';
import '../../../boards/domain/board.dart';
import '../../../boards/domain/board_deletion.dart';
import '../../../boards/domain/board_failure.dart';
import '../../../boards/presentation/board_deletion_flow.dart';
import '../../../boards/presentation/board_messages.dart';
import '../../../boards/presentation/widgets/board_deletion_widgets.dart';
import '../../../community/application/community_providers.dart';
import '../../../scrapbook/application/scrapbook_providers.dart';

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

  static void _show(
    ScaffoldMessengerState messenger,
    String message, {
    SnackBarAction? action,
  }) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), action: action, persist: false),
    );

  /// Takes a board off this user's list, with a way back.
  Future<void> _hide(BuildContext context, MyBoard board) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // This list may be gone when the user wants the board back.
    final container = ProviderScope.containerOf(context, listen: false);
    Future<bool> run(Future<void> Function(FinishedBoardsNotifier) body) async {
      try {
        await body(container.read(finishedBoardsProvider.notifier));
        return true;
      } catch (error) {
        final failure = boardFailureOf(error);
        _show(messenger, l10n.boardFailureMessage(failure));
        if (failure == BoardFailure.notAMember) {
          container.invalidate(finishedBoardsProvider);
        }
        return false;
      }
    }

    if (!await run((boards) => boards.hide(board))) return;
    _show(
      messenger,
      l10n.boardHidden,
      action: SnackBarAction(
        label: l10n.undo,
        onPressed: () => run((boards) => boards.unhide(board)),
      ),
    );
  }

  /// Asks the members to delete a board, or deletes it when there are no
  /// others.
  Future<void> _delete(BuildContext context, MyBoard board) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final BoardDeletionState? result;
    try {
      result = await askToDeleteBoard(
        context,
        container.read(boardsRepositoryProvider),
        boardId: board.board.id,
        alone: board.memberCount == 1,
      );
    } catch (error) {
      _show(
        messenger,
        l10n.boardFailureMessage(
          boardFailureOf(error),
          retryAfter: error is BoardFailureException ? error.retryAfter : null,
        ),
      );
      // Someone else may have been faster.
      container.invalidate(finishedBoardsProvider);
      return;
    }
    if (result == null) return;
    container.invalidate(finishedBoardsProvider);
    if (!result.deleted) {
      _show(messenger, l10n.deletionAsked);
      return;
    }
    container
      ..invalidate(postListProvider)
      ..invalidate(noticesProvider)
      ..read(mediaCacheProvider).removeBoard(board.board.id).ignore();
    _show(messenger, l10n.boardDeletedNamed(board.board.title));
  }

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
            onHide: () => _hide(context, page.boards[i]),
            onDelete: () => _delete(context, page.boards[i]),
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

enum _BoardAction { hide, delete }

/// One finished board: its colour and type, title and finish date, and a menu
/// to take it off the list or have it deleted.
class FinishedBoardTile extends StatelessWidget {
  const FinishedBoardTile({
    super.key,
    required this.board,
    required this.onTap,
    required this.onHide,
    required this.onDelete,
  });

  final MyBoard board;
  final VoidCallback onTap;
  final VoidCallback onHide;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final details = board.board;
    final finishedAt = details.finishedAt;

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.mdAll,
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 0, 10),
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
                            if (board.deletionPending) ...[
                              const SizedBox(height: 6),
                              BoardDeletionBadge(voted: board.deletionVoted),
                            ],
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
          ),
          PopupMenuButton<_BoardAction>(
            tooltip: l10n.finishedBoardOptions(details.title),
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) => switch (action) {
              _BoardAction.hide => onHide(),
              _BoardAction.delete => onDelete(),
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _BoardAction.hide,
                child: Text(l10n.hideBoard),
              ),
              PopupMenuItem(
                value: _BoardAction.delete,
                // One request at a time: the board has the vote.
                enabled: !board.deletionPending,
                child: Text(
                  l10n.deleteBoard,
                  style: board.deletionPending
                      ? null
                      : const TextStyle(color: AppColors.error),
                ),
              ),
            ],
          ),
        ],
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
