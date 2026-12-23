import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/stroke.dart';
import '../rendering/brush_stamps.dart';
import '../rendering/stroke_painting.dart';

/// A wave drawn with a brush; a plain line without one.
class BrushPreview extends StatelessWidget {
  const BrushPreview({
    super.key,
    required this.brush,
    this.color = AppColors.ink,
    this.size = const Size(64, 28),
  });

  final String? brush;
  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    unawaited(BrushStamps.load());
    return CustomPaint(
      size: size,
      painter: _BrushPreviewPainter(brush: brush, color: color),
    );
  }
}

class _BrushPreviewPainter extends CustomPainter {
  _BrushPreviewPainter({required this.brush, required this.color})
    : super(repaint: BrushStamps.ready);

  final String? brush;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const steps = 24;
    final width = size.height * 0.26;
    paintStroke(
      canvas,
      Stroke(
        id: '',
        tool: StrokeTool.pen,
        color: color,
        width: width,
        points: [
          for (var i = 0; i <= steps; i++) ...[
            width + (size.width - 2 * width) * i / steps,
            size.height / 2 +
                math.sin(i / steps * 2 * math.pi) * (size.height * 0.3),
          ],
        ],
        brush: brush,
      ),
    );
  }

  @override
  bool shouldRepaint(_BrushPreviewPainter oldDelegate) =>
      oldDelegate.brush != brush || oldDelegate.color != color;
}
