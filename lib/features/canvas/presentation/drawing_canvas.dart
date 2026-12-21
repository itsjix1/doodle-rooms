import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../application/canvas_controller.dart';
import '../domain/canvas_gestures.dart';
import '../rendering/canvas_painter.dart';
import '../rendering/ink_cache.dart';

/// The drawing surface: one finger draws, two fingers pan and zoom (see
/// [CanvasGestureTracker]). A mouse draws with the main button and zooms
/// with the wheel.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.controller,
    required this.semanticLabel,
    this.inset = 12,
    this.paperColor = AppColors.white,
  });

  final CanvasController controller;
  final String semanticLabel;

  /// Space around the paper at zoom 1.
  final double inset;

  final Color paperColor;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final InkCache _cache = InkCache();
  late CanvasGestureTracker _tracker = CanvasGestureTracker(widget.controller);

  @override
  void didUpdateWidget(DrawingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _tracker = CanvasGestureTracker(widget.controller);
    }
  }

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final factor = event.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1;
      widget.controller.zoomBy(factor, event.localPosition);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          controller.setViewportSize(constraints.biggest, inset: widget.inset);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              if (event.kind == PointerDeviceKind.mouse &&
                  event.buttons != kPrimaryMouseButton) {
                return;
              }
              _tracker.pointerDown(
                event.pointer,
                event.localPosition,
                timestamp: event.timeStamp,
                radius: event.radiusMajor,
              );
            },
            onPointerMove: (event) =>
                _tracker.pointerMove(event.pointer, event.localPosition),
            onPointerUp: (event) => _tracker.pointerUp(event.pointer),
            onPointerCancel: (event) => _tracker.pointerCancel(event.pointer),
            onPointerSignal: _onPointerSignal,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: CanvasPainter(
                  controller: controller,
                  cache: _cache,
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                  paperColor: widget.paperColor,
                  shadowColor: AppColors.ink.withValues(alpha: 0.10),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
