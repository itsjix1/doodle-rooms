import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../application/boards_providers.dart';
import '../domain/board.dart';
import '../domain/board_failure.dart';
import 'board_messages.dart';

/// Looks for a public board with a free seat and opens it. Shows a short
/// "finding a room" state first, and a friendly empty state with a way to
/// create a public board when nothing is free.
class QuickMatchScreen extends ConsumerStatefulWidget {
  const QuickMatchScreen({super.key});

  /// The search state stays at least this long, so it reads as a search
  /// rather than a flicker.
  static const Duration minimumSearchTime = Duration(milliseconds: 900);

  @override
  ConsumerState<QuickMatchScreen> createState() => _QuickMatchScreenState();
}

class _QuickMatchScreenState extends ConsumerState<QuickMatchScreen> {
  /// Null while searching.
  BoardFailure? _failure;

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    if (_failure != null) setState(() => _failure = null);
    final minimum = Future<void>.delayed(QuickMatchScreen.minimumSearchTime);
    try {
      final board = await ref.read(boardsRepositoryProvider).quickMatch();
      await minimum;
      ref.invalidate(myBoardsProvider);
      if (!mounted) return;
      context.pushReplacement(AppRoutes.boardPath(board.id));
    } catch (error) {
      await minimum;
      if (!mounted) return;
      setState(() => _failure = boardFailureOf(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Text(l10n.joinRandomTitle),
      ),
      body: SafeArea(
        child: switch (_failure) {
          null => const _Searching(),
          BoardFailure.noBoardAvailable => PlaceholderView(
            icon: Icons.weekend_rounded,
            title: l10n.quickMatchEmptyTitle,
            message: l10n.quickMatchEmptyMessage,
            accentColor: AppColors.mustard,
            footer: Column(
              children: [
                FilledButton.icon(
                  onPressed: () => context.go(
                    AppRoutes.createWith(visibility: BoardVisibility.public),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.quickMatchCreatePublic),
                ),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _search, child: Text(l10n.retry)),
              ],
            ),
          ),
          final failure => PlaceholderView(
            icon: Icons.cloud_off_rounded,
            title: l10n.joinRandomTitle,
            message: l10n.boardFailureMessage(failure),
            accentColor: AppColors.pink,
            footer: FilledButton(onPressed: _search, child: Text(l10n.retry)),
          ),
        },
      ),
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Semantics(
        liveRegion: true,
        label: l10n.quickMatchSearching,
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 120,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const SizedBox.square(
                    dimension: 120,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppColors.mustard,
                    ),
                  ),
                  Container(
                    width: 88,
                    height: 88,
                    decoration: const BoxDecoration(
                      color: AppColors.mustard,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.shuffle_rounded,
                      size: 40,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(l10n.quickMatchSearching, style: textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
