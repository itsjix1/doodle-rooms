import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../../boards/presentation/widgets/confirm_dialog.dart';
import '../../canvas/application/canvas_controller.dart';
import '../../canvas/domain/stroke.dart';
import '../../canvas/presentation/canvas_tools.dart';
import '../../canvas/presentation/drawing_canvas.dart';
import '../domain/avatar_drawing.dart';

/// Draws the user's own picture on a square canvas, with the tools of the
/// boards. Starts from their current drawing when they have one.
class AvatarEditorScreen extends ConsumerStatefulWidget {
  const AvatarEditorScreen({super.key});

  @override
  ConsumerState<AvatarEditorScreen> createState() => _AvatarEditorScreenState();
}

class _AvatarEditorScreenState extends ConsumerState<AvatarEditorScreen> {
  final CanvasController _canvas = CanvasController(canvasSize: kAvatarCanvas);

  /// The strokes it started with, to know whether anything changed.
  List<Stroke> _saved = const [];

  /// Made from the strokes at this revision of the document.
  AvatarDrawing _drawing = AvatarDrawing(const []);
  int _revision = 0;

  bool _saving = false;
  AuthFailure? _failure;

  @override
  void initState() {
    super.initState();
    final avatar = ref.read(currentProfileProvider).value?.avatar;
    if (avatar != null && avatar.strokes.isNotEmpty) {
      _canvas.document.restoreUnsaved(avatar.strokes);
      _saved = _canvas.document.unsaved;
    }
    _canvas.addListener(_onCanvasChanged);
    _measure();
  }

  @override
  void dispose() {
    _canvas
      ..removeListener(_onCanvasChanged)
      ..dispose();
    super.dispose();
  }

  void _onCanvasChanged() {
    if (_revision == _canvas.document.unsavedRevision) return;
    setState(() {
      _measure();
      _failure = null;
    });
  }

  void _measure() {
    _revision = _canvas.document.unsavedRevision;
    _drawing = AvatarDrawing(_canvas.document.unsaved);
  }

  bool get _changed => !listEquals(_canvas.document.unsaved, _saved);

  Future<void> _requestClose() async {
    if (_saving) return;
    if (_changed) {
      final l10n = AppLocalizations.of(context);
      final leave = await showConfirmDialog(
        context,
        title: l10n.avatarLeaveTitle,
        message: l10n.avatarLeaveMessage,
        confirmLabel: l10n.practiceLeaveConfirm,
        destructive: true,
      );
      if (!leave || !mounted) return;
    }
    _close();
  }

  /// Back to the pictures, or to the account when opened directly.
  void _close() =>
      context.canPop() ? context.pop() : context.go(AppRoutes.account);

  Future<void> _clear() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.practiceClearTitle,
      message: l10n.avatarClearMessage,
      confirmLabel: l10n.practiceClear,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _canvas.document.discardUnsaved();
    _canvas.documentChanged();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _failure = null;
    });
    _canvas
      ..cancelActiveStroke()
      ..drawingEnabled = false;
    try {
      await ref.read(authRepositoryProvider).setAvatar(_drawing.avatar);
    } catch (error) {
      if (!mounted) return;
      _canvas.drawingEnabled = true;
      setState(() {
        _saving = false;
        _failure = failureOf(error);
      });
      return;
    }
    if (!mounted) return;
    ref.invalidate(currentProfileProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.accountSaved)));
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final paper =
        ref.watch(currentProfileProvider).value?.avatarColor ??
        AppColors.lavender;
    // Only eraser strokes leave nothing to see.
    final hasInk = _drawing.strokes.any((s) => s.tool != StrokeTool.eraser);
    final problem = switch (_failure) {
      _ when !_drawing.fits => l10n.avatarTooDetailed,
      final failure? => l10n.authFailureMessage(failure),
      null => null,
    };

    return PopScope(
      canPop: !_changed && !_saving && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: TaskScaffold(
        closeIcon: true,
        onClose: _requestClose,
        title: l10n.avatarEditorTitle,
        actions: [
          IconButton(
            tooltip: l10n.practiceClear,
            onPressed: _drawing.isEmpty || _saving ? null : _clear,
            icon: const Icon(Icons.layers_clear_outlined),
          ),
          const SizedBox(width: 4),
        ],
        bottomAction: LoadingButton(
          label: l10n.accountSave,
          loading: _saving,
          onPressed: _changed && hasInk && _drawing.fits ? _save : null,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Semantics(
                liveRegion: problem != null,
                child: Text(
                  problem ?? l10n.avatarEditorHint,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: problem == null
                        ? AppColors.mutedText
                        : AppColors.error,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DrawingCanvas(
                    controller: _canvas,
                    semanticLabel: l10n.avatarCanvasLabel,
                    paperColor: paper,
                  ),
                  IgnorePointer(
                    child: CustomPaint(painter: _CirclePainter(_canvas)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: CanvasTools(controller: _canvas, brushes: false),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shades what lies outside of the circle that others will see.
class _CirclePainter extends CustomPainter {
  _CirclePainter(this.controller) : super(repaint: controller.paintSignal);

  final CanvasController controller;

  @override
  void paint(Canvas canvas, Size size) {
    final paper = controller.viewport.canvasRect;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(paper)
          ..addOval(paper),
        Paint()..color = AppColors.background.withValues(alpha: 0.6),
      )
      ..drawOval(
        paper,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = AppColors.ink.withValues(alpha: 0.35),
      );
  }

  @override
  bool shouldRepaint(_CirclePainter oldDelegate) =>
      oldDelegate.controller != controller;
}
