import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../boards/application/boards_providers.dart';
import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../challenge/domain/challenge.dart' show PromptMood;
import '../../challenge/presentation/challenge_widgets.dart'
    show ChallengeMessages, MoodChip, challengePrimaryStyle;
import '../../progress/presentation/progress_messages.dart';
import '../application/daily_idea_providers.dart';
import '../domain/daily_idea.dart';

/// The idea of the day on Home, until the user takes it off. Takes no space
/// when there is none.
class DailyIdeaCard extends ConsumerStatefulWidget {
  const DailyIdeaCard({super.key});

  @override
  ConsumerState<DailyIdeaCard> createState() => _DailyIdeaCardState();
}

class _DailyIdeaCardState extends ConsumerState<DailyIdeaCard> {
  bool _opening = false;
  BoardFailure? _failure;

  static const ButtonStyle _narrow = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
  );

  static Widget _label(String text) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

  /// A private board with as few seats as there can be, open at once.
  Future<void> _drawAlone(DailyIdea idea) async {
    final languageCode = AppLocalizations.of(context).localeName;
    setState(() {
      _opening = true;
      _failure = null;
    });
    BoardFailure? failure;
    try {
      final board = await ref
          .read(dailyIdeaRepositoryProvider)
          .createBoard(
            idea: idea,
            title: idea.boardTitle(languageCode),
            maxPlayers: kBoardMinPlayers,
            visibility: BoardVisibility.private,
          );
      if (!mounted) return;
      ref.invalidate(myBoardsProvider);
      context.push(AppRoutes.boardPath(board.id)).ignore();
    } on Object catch (error) {
      failure = boardFailureOf(error);
    }
    if (!mounted) return;
    if (failure == BoardFailure.ideaNotAvailable) {
      ref.invalidate(dailyIdeaProvider);
    }
    setState(() {
      _opening = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final idea = ref.watch(homeIdeaProvider);
    if (idea == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: AppColors.outline),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 20,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.dailyIdeaTitle,
                        style: textTheme.titleSmall,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.dailyIdeaDismiss,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: _opening
                        ? null
                        : () => ref
                              .read(dismissedIdeaProvider.notifier)
                              .dismiss(idea),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    IdeaText(idea: idea),
                    if (_failure case final failure?) ...[
                      const SizedBox(height: 12),
                      FormErrorBanner(
                        message: l10n.boardFailureMessage(failure),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            style: challengePrimaryStyle().merge(_narrow),
                            onPressed: _opening
                                ? null
                                : () => context.push(
                                    AppRoutes.createWith(idea: true),
                                  ),
                            child: _label(l10n.dailyIdeaTogether),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            style: _narrow,
                            onPressed: _opening ? null : () => _drawAlone(idea),
                            child: _label(l10n.dailyIdeaAlone),
                          ),
                        ),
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

/// An idea with its mood.
class IdeaText extends StatelessWidget {
  const IdeaText({super.key, required this.idea});

  final DailyIdea idea;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.textOf(idea.text),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (idea.mood case final PromptMood mood) ...[
          const SizedBox(height: 8),
          Semantics(
            label: l10n.moodName(mood),
            excludeSemantics: true,
            child: PillLabel(
              text: '${l10n.moodName(mood)} ${mood.emoji}',
              backgroundColor: MoodChip.colorOf(mood),
            ),
          ),
        ],
      ],
    );
  }
}

/// What a board is about, above its canvas; nothing for a board without an
/// idea. A long idea is cut to two lines until it is tapped.
class BoardIdeaBar extends ConsumerStatefulWidget {
  const BoardIdeaBar({super.key, required this.boardId});

  final String boardId;

  @override
  ConsumerState<BoardIdeaBar> createState() => _BoardIdeaBarState();
}

class _BoardIdeaBarState extends ConsumerState<BoardIdeaBar> {
  bool _whole = false;

  @override
  Widget build(BuildContext context) {
    final idea = ref.watch(boardIdeaProvider(widget.boardId)).value;
    if (idea == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final text = l10n.textOf(idea.text);
    return Semantics(
      container: true,
      label: l10n.boardIdeaLabel(text),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => setState(() => _whole = !_whole),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 20,
                color: AppColors.teal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: _whole ? null : 2,
                  overflow: _whole ? null : TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
