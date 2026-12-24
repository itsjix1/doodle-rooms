import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../canvas/application/canvas_controller.dart';
import '../../canvas/presentation/canvas_tools.dart';
import '../application/scrapbook_session.dart';
import '../data/board_items_repository.dart';
import '../domain/board_item.dart';

/// What the buttons under a scrapbook do.
class ScrapbookActions {
  const ScrapbookActions({
    required this.addFromGallery,
    required this.takePhoto,
    required this.addNote,
    required this.editNote,
    required this.delete,
  });

  final VoidCallback addFromGallery;
  final VoidCallback takePhoto;
  final VoidCallback addNote;
  final void Function(BoardItem item) editNote;
  final void Function(BoardItem item) delete;
}

/// The tools of a scrapbook: a switch between drawing and arranging, and the
/// tools of the chosen one. Both take the same space, so the canvas does not
/// jump.
class ScrapbookTools extends StatelessWidget {
  const ScrapbookTools({
    super.key,
    required this.session,
    required this.controller,
    required this.actions,
    required this.preparing,
  });

  final ScrapbookSession session;
  final CanvasController controller;
  final ScrapbookActions actions;

  /// A photo is being prepared for its upload.
  final bool preparing;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeSwitch(session: session, controller: controller),
          if (session.mode == ScrapbookMode.draw)
            CanvasTools(controller: controller)
          else ...[
            SizedBox(
              height: kMinTouchTarget,
              child: _Selection(session: session, actions: actions),
            ),
            const SizedBox(height: 4),
            _AddBar(
              // Nothing is added before it is known what is there.
              actions: session.loadState == ItemsLoadState.ready
                  ? actions
                  : null,
              preparing: preparing,
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.session, required this.controller});

  final ScrapbookSession session;
  final CanvasController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: kMinTouchTarget,
      // Stretched, its border would be higher than its fill.
      child: Center(
        child: SegmentedButton<ScrapbookMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: ScrapbookMode.draw,
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: Text(l10n.scrapbookModeDraw),
            ),
            ButtonSegment(
              value: ScrapbookMode.arrange,
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(l10n.scrapbookModeArrange),
            ),
          ],
          selected: {session.mode},
          onSelectionChanged: (selection) {
            controller.eyedropper.cancel();
            session.setMode(selection.first);
          },
        ),
      ),
    );
  }
}

/// What can be done with the selected item.
class _Selection extends StatelessWidget {
  const _Selection({required this.session, required this.actions});

  final ScrapbookSession session;
  final ScrapbookActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = session.selected;
    if (item == null) {
      return Center(
        child: Text(
          l10n.scrapbookHint,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppColors.mutedText),
        ),
      );
    }
    final pending = session.pendingOf(item.id);
    if (pending != null) {
      if (!pending.failed) {
        return Center(
          child: Text(
            l10n.itemSaving,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.mutedText),
          ),
        );
      }
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            TextButton.icon(
              onPressed: () => session.retryAdding(item.id),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              onPressed: () => session.discardAdding(item.id),
              icon: const Icon(Icons.close_rounded),
              label: Text(l10n.itemDiscard),
            ),
          ],
        ),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: l10n.itemToFront,
          onPressed: () => session.reorder(item.id, ItemOrder.front),
          icon: const Icon(Icons.flip_to_front_rounded),
        ),
        IconButton(
          tooltip: l10n.itemToBack,
          onPressed: () => session.reorder(item.id, ItemOrder.back),
          icon: const Icon(Icons.flip_to_back_rounded),
        ),
        if (session.canEdit(item))
          IconButton(
            tooltip: l10n.noteTitleEdit,
            onPressed: () => actions.editNote(item),
            icon: const Icon(Icons.edit_note_rounded),
          ),
        if (session.canDelete(item))
          IconButton(
            tooltip: l10n.itemDelete,
            color: AppColors.error,
            onPressed: () => actions.delete(item),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    );
  }
}

/// Dark pill with the ways to add something, like the drawing tool bar.
class _AddBar extends StatelessWidget {
  const _AddBar({required this.actions, required this.preparing});

  final ScrapbookActions? actions;
  final bool preparing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 64,
      padding: const EdgeInsets.all(8),
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: AppRadius.pillAll,
        boxShadow: [
          BoxShadow(
            color: Color(0x261E1E24),
            blurRadius: 24,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: preparing
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.pink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.photoPreparing,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: AppColors.white),
                    ),
                  ),
                ],
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: _AddButton(
                    icon: Icons.photo_outlined,
                    label: l10n.addFromGallery,
                    onPressed: actions?.addFromGallery,
                  ),
                ),
                Flexible(
                  child: _AddButton(
                    icon: Icons.photo_camera_outlined,
                    label: l10n.addFromCamera,
                    onPressed: actions?.takePhoto,
                  ),
                ),
                Flexible(
                  child: _AddButton(
                    icon: Icons.sticky_note_2_outlined,
                    label: l10n.addNote,
                    onPressed: actions?.addNote,
                  ),
                ),
              ],
            ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      foregroundColor: AppColors.white,
      disabledForegroundColor: AppColors.onInkMuted,
      minimumSize: const Size(64, kMinTouchTarget),
      padding: const EdgeInsets.symmetric(horizontal: 10),
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: 22),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Over the canvas when the photos and notes could not be loaded.
class ItemsLoadFailedBanner extends StatelessWidget {
  const ItemsLoadFailedBanner({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: AppColors.mustard,
          borderRadius: AppRadius.smAll,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
            child: Row(
              children: [
                Expanded(child: Text(l10n.scrapbookLoadFailed)),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.ink),
                  onPressed: onRetry,
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
