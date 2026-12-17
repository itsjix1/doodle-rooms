import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';

/// Friendly empty state shown to guests in place of their active boards.
class GuestBoardsPrompt extends StatelessWidget {
  const GuestBoardsPrompt({super.key, required this.onSignUp});

  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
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
              child: const Icon(
                Icons.draw_rounded,
                size: 30,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.guestBoardsTitle,
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.guestBoardsMessage,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onSignUp,
            child: Text(l10n.welcomeCreateAccount),
          ),
        ],
      ),
    );
  }
}
