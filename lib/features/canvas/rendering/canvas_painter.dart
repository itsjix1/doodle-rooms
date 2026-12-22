import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../application/canvas_controller.dart';
import 'ink_cache.dart';
import 'stroke_geometry.dart';

/// Paints the paper, the cached ink, the strokes other members are drawing
/// and the stroke under the finger.
///
/// The ink is drawn in its own layer over the paper, so eraser strokes
/// (BlendMode.clear) remove ink only and the paper stays white.
class CanvasPainter extends CustomPainter {
  CanvasPainter({
    required this.controller,
    required this.cache,
    required this.devicePixelRatio,
    this.paperColor = const Color(0xFFFFFFFF),
    this.shadowColor = const Color(0x1A1E1E24),
  }) : super(repaint: Listenable.merge([controller, controller.paintSignal]));

  final CanvasController controller;
  final InkCache cache;
  final double devicePixelRatio;
  final Color paperColor;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final viewport = controller.viewport;
    if (viewport.size.isEmpty) return;
    // Zoomed in, the paper is larger than the view: never paint outside it.
    canvas.clipRect(Offset.zero & size);
    final paper = viewport.canvasRect;

    canvas.drawRect(
      paper.shift(const Offset(0, 2)).inflate(1),
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRect(paper, Paint()..color = paperColor);

    cache.sync(
      controller.document,
      viewport,
      devicePixelRatio,
      allowDetail: !controller.isTransforming,
    );

    canvas
      ..save()
      ..clipRect(paper)
      ..saveLayer(paper, Paint());
    cache.paint(canvas, viewport);

    // Strokes in progress go on top, in the same layer, so a live eraser
    // clears the ink under it just like it will once it is saved.
    final remote = controller.remoteActive;
    cache.retainLive(remote.map((s) => s.id));
    final active = controller.activeStroke;
    if (remote.isNotEmpty || active != null) {
      canvas
        ..save()
        ..translate(viewport.canvasRect.left, viewport.canvasRect.top)
        ..scale(viewport.scale);
      for (final stroke in remote) {
        canvas.drawPath(
          cache.liveOutline(
            stroke.id,
            stroke.points,
            stroke.width,
            brush: stroke.brush,
          ),
          strokePaint(stroke.tool, stroke.color),
        );
      }
      if (active != null) {
        canvas.drawPath(
          inkPath(
            active.points,
            active.width,
            brush: active.brush,
            complete: false,
          ),
          strokePaint(active.tool, active.color),
        );
      }
      canvas.restore();
    }
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(CanvasPainter oldDelegate) =>
      oldDelegate.controller != controller ||
      oldDelegate.cache != cache ||
      oldDelegate.devicePixelRatio != devicePixelRatio ||
      oldDelegate.paperColor != paperColor;
}
