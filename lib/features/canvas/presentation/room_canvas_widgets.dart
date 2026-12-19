import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../application/board_canvas_session.dart';

/// Pink "Save" pill for the top bar, with a badge counting unsaved
/// strokes.
class SaveDrawingButton extends StatelessWidget {
  const SaveDrawingButton({
    super.key,
    required this.unsavedCount,
    required this.saving,
    required this.onPressed,
  });

  final int unsavedCount;
  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final enabled = unsavedCount > 0 && !saving;
    final badge = unsavedCount > 99 ? '99+' : '$unsavedCount';

    return Semantics(
      button: true,
      enabled: enabled,
      label: saving ? l10n.savingDrawing : l10n.saveDrawingLabel(unsavedCount),
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.pink,
              foregroundColor: AppColors.ink,
              disabledBackgroundColor: AppColors.pink.withValues(alpha: 0.4),
              disabledForegroundColor: AppColors.ink.withValues(alpha: 0.55),
              minimumSize: const Size(72, 40),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: enabled ? onPressed : null,
            child: saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.ink,
                    ),
                  )
                : Text(l10n.saveDrawing),
          ),
          if (unsavedCount > 0)
            PositionedDirectional(
              top: 0,
              end: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 22),
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: AppRadius.pillAll,
                  border: Border.all(color: AppColors.background, width: 2),
                ),
                child: Text(
                  badge,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small banner over the canvas: strokes from an earlier visit were
/// restored from this device and are not saved yet.
class DraftBanner extends StatelessWidget {
  const DraftBanner({super.key, required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.mustard,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: const Color(0x331E1E24),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.edit_note_rounded, size: 20, color: AppColors.ink),
            const SizedBox(width: 6),
            Semantics(
              liveRegion: true,
              child: Text(l10n.draftBanner, style: textTheme.labelLarge),
            ),
            IconButton(
              tooltip: l10n.draftBannerDismiss,
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

enum LeaveUnsavedChoice { save, keepDraft, discard }

/// Asks what to do with unsaved strokes before leaving the room. Null
/// means stay.
Future<LeaveUnsavedChoice?> showLeaveUnsavedDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showDialog<LeaveUnsavedChoice>(
    context: context,
    builder: (dialogContext) {
      void choose(LeaveUnsavedChoice choice) =>
          Navigator.of(dialogContext).pop(choice);
      return AlertDialog(
        backgroundColor: AppColors.background,
        title: Text(l10n.leaveUnsavedTitle),
        content: Text(l10n.leaveUnsavedMessage),
        actionsOverflowButtonSpacing: 4,
        actions: [
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pink,
                    foregroundColor: AppColors.ink,
                  ),
                  onPressed: () => choose(LeaveUnsavedChoice.save),
                  child: Text(l10n.saveDrawing),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => choose(LeaveUnsavedChoice.keepDraft),
                  child: Text(l10n.leaveKeepDraft),
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.error,
                    minimumSize: const Size(64, kMinTouchTarget),
                  ),
                  onPressed: () => choose(LeaveUnsavedChoice.discard),
                  child: Text(l10n.leaveDiscard),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Shows the canvas of [session] once its strokes are loaded; until then
/// that they are loading, or why they could not be.
class CanvasLoadView extends StatelessWidget {
  const CanvasLoadView({
    super.key,
    required this.session,
    required this.builder,
  });

  final BoardCanvasSession session;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.loadState) {
        CanvasLoadState.loading => Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.canvasLoading,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
        CanvasLoadState.failed => PlaceholderView(
          icon: Icons.cloud_off_rounded,
          title: l10n.canvasLoadError,
          message: l10n.boardFailureMessage(
            session.loadFailure ?? BoardFailure.unknown,
          ),
          footer: FilledButton(
            onPressed: session.load,
            child: Text(l10n.retry),
          ),
        ),
        CanvasLoadState.ready => builder(context),
      },
    );
  }
}
