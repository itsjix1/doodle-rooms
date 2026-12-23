import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';

/// Small chip with the finish votes so far, e.g. "2/3 to finish".
class FinishVoteChip extends StatelessWidget {
  const FinishVoteChip({
    super.key,
    required this.votes,
    required this.members,
    this.maxWidth = double.infinity,
  });

  final int votes;
  final int members;

  /// With less room than the text needs, only the numbers are shown.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600);
    final text = l10n.finishVoteProgress(votes, members);
    const icon = 16.0, gap = 4.0;
    var padding = 10.0;
    final needed = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = needed.width + icon + gap + 2 * padding <= maxWidth;
    needed.dispose();
    if (!fits) padding = 8;
    return Semantics(
      container: true,
      label: l10n.finishVoteProgressLabel(votes, members),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.lavender,
              borderRadius: AppRadius.pillAll,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padding, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.flag_rounded,
                    size: icon,
                    color: AppColors.ink,
                  ),
                  const SizedBox(width: gap),
                  Text(fits ? text : '$votes/$members', style: style),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Banner over the canvas of a finished board.
class BoardFinishedBanner extends StatelessWidget {
  const BoardFinishedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.teal,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: const Color(0x331E1E24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: AppColors.white,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.boardFinishedBanner,
                  style: textTheme.labelLarge?.copyWith(color: AppColors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks to save unsaved strokes before voting to finish. True: save, then
/// go on to the vote.
Future<bool> showSaveBeforeVoteDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final save = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.background,
      title: Text(l10n.finishSaveFirstTitle),
      content: Text(l10n.finishSaveFirstMessage),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.ink),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.pink,
            foregroundColor: AppColors.ink,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.finishSaveAndContinue),
        ),
      ],
    ),
  );
  return save ?? false;
}

/// Shown when the board finishes while the room is open.
Future<void> showBoardFinishedDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final textTheme = Theme.of(context).textTheme;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 120,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    for (final (dx, dy, color, size) in const [
                      (-46.0, -30.0, AppColors.pink, 12.0),
                      (48.0, -26.0, AppColors.mustard, 10.0),
                      (-50.0, 26.0, AppColors.lavender, 9.0),
                      (50.0, 30.0, AppColors.orange, 12.0),
                      (0.0, -44.0, AppColors.teal, 8.0),
                    ])
                      Transform.translate(
                        offset: Offset(dx, dy),
                        child: Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        color: AppColors.mustard,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.celebration_rounded,
                        size: 40,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(
                l10n.boardFinishedTitle,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.boardFinishedMessage,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.boardFinishedView),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
