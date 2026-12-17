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
import 'board_tile.dart';

/// The signed-in user's active boards, two per row, with loading, empty
/// and error states.
class MyBoardsSection extends ConsumerWidget {
  const MyBoardsSection({super.key, required this.onCreate});

  /// Opens board creation from the empty state.
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final boards = ref.watch(myBoardsProvider);

    return switch (boards) {
      AsyncValue(value: final List<MyBoard> boards) =>
        boards.isEmpty
            ? _EmptyBoards(onCreate: onCreate)
            : _BoardGrid(boards: boards),
      AsyncValue(error: final Object error) => _MessageCard(
        icon: Icons.cloud_off_rounded,
        title: l10n.myBoardsError,
        message: l10n.boardFailureMessage(boardFailureOf(error)),
        action: FilledButton(
          onPressed: () => ref.invalidate(myBoardsProvider),
          child: Text(l10n.retry),
        ),
      ),
      _ => const _LoadingBoards(),
    };
  }
}

class _BoardGrid extends StatelessWidget {
  const _BoardGrid({required this.boards});

  final List<MyBoard> boards;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var row = 0; row < boards.length; row += 2) ...[
          if (row > 0) const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = row; i < row + 2; i++) ...[
                  if (i > row) const SizedBox(width: 14),
                  Expanded(
                    child: i < boards.length
                        ? BoardTile(
                            board: boards[i],
                            onTap: () => context.push(
                              AppRoutes.boardPath(boards[i].board.id),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Static placeholder tiles (no animation, so the screen settles).
class _LoadingBoards extends StatelessWidget {
  const _LoadingBoards();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget tile() => Expanded(
      child: Container(
        height: 190,
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.6),
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: AppColors.outline),
        ),
      ),
    );

    return Semantics(
      label: l10n.myBoardsLoading,
      container: true,
      child: Row(children: [tile(), const SizedBox(width: 14), tile()]),
    );
  }
}

class _EmptyBoards extends StatelessWidget {
  const _EmptyBoards({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _MessageCard(
      icon: Icons.draw_rounded,
      title: l10n.myBoardsEmptyTitle,
      message: l10n.myBoardsEmptyMessage,
      action: FilledButton(
        onPressed: onCreate,
        child: Text(l10n.myBoardsEmptyAction),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.mustard,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: AppColors.ink),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          action,
        ],
      ),
    );
  }
}
