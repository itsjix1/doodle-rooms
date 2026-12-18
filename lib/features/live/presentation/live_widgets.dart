import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../../canvas/application/canvas_controller.dart';
import '../application/board_live_session.dart';

/// Other members' pens over the canvas: a dot in their colour with their
/// name, following the viewport. Fades out when the pen stops.
class RemoteCursorsLayer extends StatefulWidget {
  const RemoteCursorsLayer({
    super.key,
    required this.session,
    required this.controller,
  });

  final BoardLiveSession session;
  final CanvasController controller;

  static const double dotSize = 12;

  @override
  State<RemoteCursorsLayer> createState() => _RemoteCursorsLayerState();
}

class _RemoteCursorsLayerState extends State<RemoteCursorsLayer> {
  late Listenable _listenable;
  bool _rebuildScheduled = false;

  @override
  void initState() {
    super.initState();
    _listenable = _merge()..addListener(_changed);
  }

  @override
  void didUpdateWidget(RemoteCursorsLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.controller != widget.controller) {
      _listenable.removeListener(_changed);
      _listenable = _merge()..addListener(_changed);
    }
  }

  @override
  void dispose() {
    _listenable.removeListener(_changed);
    super.dispose();
  }

  Listenable _merge() => Listenable.merge([
    widget.session.cursorChanges,
    widget.controller.paintSignal,
  ]);

  void _changed() {
    if (widget.session.cursors.isEmpty && !_hadCursors) return;
    // The viewport also changes while the canvas lays out: rebuild after
    // that frame instead of in the middle of it.
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_rebuildScheduled) return;
      _rebuildScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  bool _hadCursors = false;

  @override
  Widget build(BuildContext context) {
    final cursors = widget.session.cursors;
    _hadCursors = cursors.isNotEmpty;
    final viewport = widget.controller.viewport;
    final width = viewport.size.width;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (final cursor in cursors)
              if (widget.session.memberOf(cursor.userId) case final member?)
                _Cursor(
                  key: ValueKey(cursor.userId),
                  position: viewport.toScreen(cursor.position),
                  visible: cursor.visible,
                  name: member.displayName,
                  color: member.avatarColor,
                  labelOnLeft:
                      viewport.toScreen(cursor.position).dx > width * 0.65,
                  stackWidth: width,
                ),
          ],
        ),
      ),
    );
  }
}

class _Cursor extends StatelessWidget {
  const _Cursor({
    super.key,
    required this.position,
    required this.visible,
    required this.name,
    required this.color,
    required this.labelOnLeft,
    required this.stackWidth,
  });

  final double stackWidth;
  final Offset position;
  final bool visible;
  final String name;
  final Color color;
  final bool labelOnLeft;

  @override
  Widget build(BuildContext context) {
    const dot = RemoteCursorsLayer.dotSize;
    final textTheme = Theme.of(context).textTheme;
    final label = Container(
      constraints: const BoxConstraints(maxWidth: 120),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadius.pillAll,
        border: Border.all(color: AppColors.white, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x261E1E24),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.labelSmall?.copyWith(
          color: AppColors.ink,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );

    // Screen coordinates (left/right whatever the text direction), with
    // the dot's center on the pen.
    return Positioned(
      left: labelOnLeft ? null : position.dx - dot / 2,
      right: labelOnLeft ? stackWidth - position.dx - dot / 2 : null,
      top: position.dy - dot / 2,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        child: _row(label, dot, reversed: labelOnLeft),
      ),
    );
  }

  Widget _row(Widget label, double dot, {required bool reversed}) {
    final dotWidget = Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.ink, width: 2),
      ),
    );
    final children = [
      dotWidget,
      const SizedBox(width: 4),
      Padding(padding: const EdgeInsets.only(top: 10), child: label),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      textDirection: TextDirection.ltr,
      children: reversed ? children.reversed.toList() : children,
    );
  }
}

/// Small pill over the canvas while the live connection is restored.
class LiveReconnectingPill extends StatelessWidget {
  const LiveReconnectingPill({super.key, this.label});

  /// Defaults to the live connection's message.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.pillAll,
          border: Border.all(color: AppColors.outline),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A1E1E24),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label ?? l10n.liveReconnecting,
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
