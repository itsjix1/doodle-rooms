import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../application/canvas_controller.dart';
import '../domain/canvas_gestures.dart';
import '../rendering/canvas_cover.dart';
import '../rendering/canvas_painter.dart';
import '../rendering/eyedropper_pictures.dart';
import '../rendering/ink_cache.dart';
import 'magnifier.dart';

/// The drawing surface: one finger draws, two fingers pan and zoom (see
/// [CanvasGestureTracker]). A mouse draws with the main button and zooms
/// with the wheel. While the eyedropper is active, the finger picks a colour,
/// with a magnifier above it.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.controller,
    required this.semanticLabel,
    this.inset = 12,
    this.paperColor = AppColors.white,
    this.cover,
  });

  final CanvasController controller;
  final String semanticLabel;

  /// Space around the paper at zoom 1.
  final double inset;

  final Color paperColor;

  /// What someone else paints over the drawing, for the eyedropper.
  final CanvasCover? cover;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final InkCache _cache = InkCache();
  late CanvasGestureTracker _tracker = CanvasGestureTracker(widget.controller);

  final OverlayPortalController _magnifier = OverlayPortalController();
  final LayerLink _link = LayerLink();

  /// While the eyedropper is active.
  EyedropperPictures? _pictures;
  double _pixelRatio = 1;

  @override
  void initState() {
    super.initState();
    widget.controller.eyedropper.addListener(_onEyedropper);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    if (pixelRatio == _pixelRatio) return;
    _pixelRatio = pixelRatio;
    if (_pictures != null) _takePictures();
  }

  @override
  void didUpdateWidget(DrawingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _tracker = CanvasGestureTracker(widget.controller);
      oldWidget.controller.eyedropper.removeListener(_onEyedropper);
      widget.controller.eyedropper.addListener(_onEyedropper);
      _pictures?.dispose();
      _pictures = null;
      // The portal cannot be changed while it is built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onEyedropper();
      });
    } else if (_pictures != null &&
        (oldWidget.cover != widget.cover ||
            oldWidget.paperColor != widget.paperColor)) {
      _takePictures();
    }
  }

  void _onEyedropper() {
    final isActive = widget.controller.eyedropper.isActive;
    if (isActive && _pictures == null) {
      _takePictures();
    } else if (!isActive) {
      _pictures?.dispose();
      _pictures = null;
    }
    if (isActive != _magnifier.isShowing) _magnifier.toggle();
  }

  void _takePictures() {
    _pictures?.dispose();
    _pictures = EyedropperPictures(
      controller: widget.controller,
      cache: _cache,
      pixelRatio: _pixelRatio,
      paperColor: widget.paperColor,
      cover: widget.cover,
    );
  }

  @override
  void dispose() {
    widget.controller.eyedropper.removeListener(_onEyedropper);
    _pictures?.dispose();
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
            // Over everything there is on the canvas, and a layer of its own:
            // nothing below is painted again when the finger moves.
            child: OverlayPortal(
              controller: _magnifier,
              overlayChildBuilder: (context) => Align(
                alignment: Alignment.topLeft,
                child: CompositedTransformFollower(
                  link: _link,
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: constraints.biggest,
                        painter: MagnifierPainter(controller.eyedropper),
                      ),
                    ),
                  ),
                ),
              ),
              child: CompositedTransformTarget(
                link: _link,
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
              ),
            ),
          );
        },
      ),
    );
  }
}
