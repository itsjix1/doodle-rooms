import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/stroke.dart';
import '../rendering/stroke_geometry.dart';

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
  Widget build(BuildContext context) => CustomPaint(
    size: size,
    painter: _BrushPreviewPainter(brush: brush, color: color),
  );
}

class _BrushPreviewPainter extends CustomPainter {
  const _BrushPreviewPainter({required this.brush, required this.color});

  final String? brush;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const steps = 24;
    final width = size.height * 0.26;
    canvas.drawPath(
      inkPath(
        [
          for (var i = 0; i <= steps; i++) ...[
            width + (size.width - 2 * width) * i / steps,
            size.height / 2 +
                math.sin(i / steps * 2 * math.pi) * (size.height * 0.3),
          ],
        ],
        width,
        brush: brush,
      ),
      strokePaint(StrokeTool.pen, color),
    );
  }

  @override
  bool shouldRepaint(_BrushPreviewPainter oldDelegate) =>
      oldDelegate.brush != brush || oldDelegate.color != color;
}
