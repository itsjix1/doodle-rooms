import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/account_gate.dart';
import '../../boards/presentation/widgets/confirm_dialog.dart';
import '../application/canvas_controller.dart';
import 'canvas_tools.dart';
import 'drawing_canvas.dart';

/// A canvas for trying the drawing tools alone, open to guests.
///
/// Local only: the drawing lives in this screen's [CanvasController] and
/// nothing is sent, saved or kept as a draft. Leaving with ink asks first,
/// because the drawing is gone afterwards. Guests see an invitation to sign
/// up and draw with friends.
class PracticeCanvasScreen extends ConsumerStatefulWidget {
  const PracticeCanvasScreen({super.key});

  @override
  ConsumerState<PracticeCanvasScreen> createState() =>
      _PracticeCanvasScreenState();
}

class _PracticeCanvasScreenState extends ConsumerState<PracticeCanvasScreen> {
  final CanvasController _canvas = CanvasController();

  @override
  void dispose() {
    _canvas.dispose();
    super.dispose();
  }

  /// Strokes on the canvas (all of them are local, so "unsaved").
  bool get _hasInk => _canvas.document.hasUnsaved;

  /// True when there is no ink, or the user agrees to lose it.
  Future<bool> _confirmLeave() async {
    if (!_hasInk) return true;
    final l10n = AppLocalizations.of(context);
    return showConfirmDialog(
      context,
      title: l10n.practiceLeaveTitle,
      message: l10n.practiceLeaveMessage,
      confirmLabel: l10n.practiceLeaveConfirm,
      destructive: true,
    );
  }

  Future<void> _requestClose() async {
    if (!await _confirmLeave() || !mounted) return;
    closeTask(context);
  }

  Future<void> _clear() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.practiceClearTitle,
      message: l10n.practiceClearMessage,
      confirmLabel: l10n.practiceClear,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _canvas.document.discardUnsaved();
    _canvas.documentChanged();
  }

  Future<void> _signUp() async {
    if (!await _confirmLeave() || !mounted) return;
    await showAccountGateSheet(context, returnTo: AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isGuest = !ref.watch(isSignedInProvider);

    return ListenableBuilder(
      listenable: _canvas,
      builder: (context, _) => PopScope(
        // Ink: ask first. Opened without a page below: back goes home
        // instead of leaving the app.
        canPop: !_hasInk && context.canPop(),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _requestClose();
        },
        child: TaskScaffold(
          closeIcon: true,
          onClose: _requestClose,
          title: l10n.practiceScreenTitle,
          actions: [
            IconButton(
              tooltip: l10n.practiceClear,
              onPressed: _hasInk ? _clear : null,
              icon: const Icon(Icons.layers_clear_outlined),
            ),
            const SizedBox(width: 4),
          ],
          body: Column(
            children: [
              if (isGuest)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                  child: PracticeGuestBanner(onSignUp: _signUp),
                ),
              Expanded(
                child: DrawingCanvas(
                  controller: _canvas,
                  semanticLabel: l10n.canvasLabel,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: CanvasTools(controller: _canvas),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Invitation over the practice canvas for guests: sign up to draw with
/// friends.
class PracticeGuestBanner extends StatelessWidget {
  const PracticeGuestBanner({super.key, required this.onSignUp});

  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: AppColors.lavender,
          borderRadius: AppRadius.lgAll,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
            child: Row(
              children: [
                const ExcludeSemantics(
                  child: Icon(
                    Icons.favorite_rounded,
                    size: 20,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.practiceGuestBanner,
                    style: textTheme.labelLarge,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pink,
                    foregroundColor: AppColors.ink,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: onSignUp,
                  child: Text(l10n.practiceSignUp),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
