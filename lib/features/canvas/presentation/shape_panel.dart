import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../application/canvas_controller.dart';
import '../domain/canvas_shape.dart';
import '../domain/stroke.dart';
import '../rendering/stroke_geometry.dart';

/// The name of [shape]; that of lines drawn by hand for null.
String shapeName(AppLocalizations l10n, CanvasShape? shape) => switch (shape) {
  null => l10n.shapeFreehand,
  CanvasShape.line => l10n.shapeLine,
  CanvasShape.arrow => l10n.shapeArrow,
  CanvasShape.rectangle => l10n.shapeRectangle,
  CanvasShape.square => l10n.shapeSquare,
  CanvasShape.rounded => l10n.shapeRounded,
  CanvasShape.circle => l10n.shapeCircle,
  CanvasShape.ellipse => l10n.shapeEllipse,
  CanvasShape.hexagon => l10n.shapeHexagon,
  CanvasShape.bubble => l10n.shapeBubble,
};

/// What the pen and the marker can draw: lines by hand, or one of the shapes.
class ShapePanel extends StatelessWidget {
  const ShapePanel({
    super.key,
    required this.controller,
    required this.onPicked,
  });

  final CanvasController controller;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    const shapes = [null, ...CanvasShape.values];
    final screen = MediaQuery.sizeOf(context);
    // Large text needs wider cells, and fewer of them in a row.
    final isLarge = MediaQuery.textScalerOf(context).scale(10) > 11;
    final columns = isLarge ? 3 : 5;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: Material(
        color: AppColors.surface,
        elevation: 6,
        shadowColor: const Color(0x401E1E24),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(screen.width - 24, 348),
            maxHeight: screen.height * 0.5,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < shapes.length; i += columns)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child: j < shapes.length
                              ? _ShapeCell(
                                  key: ValueKey(shapes[j]),
                                  shape: shapes[j],
                                  selected: controller.shape == shapes[j],
                                  onTap: () {
                                    controller.setShape(shapes[j]);
                                    onPicked();
                                  },
                                )
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShapeCell extends StatelessWidget {
  const _ShapeCell({
    super.key,
    required this.shape,
    required this.selected,
    required this.onTap,
  });

  final CanvasShape? shape;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = shapeName(AppLocalizations.of(context), shape);
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.smAll,
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.fromLTRB(1, 10, 1, 6),
          decoration: BoxDecoration(
            color: selected ? const Color(0x33F07C9B) : Colors.transparent,
            borderRadius: AppRadius.smAll,
            border: Border.all(
              color: selected ? AppColors.ink : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShapeIcon(shape: shape, size: 34, color: AppColors.ink),
              const SizedBox(height: 6),
              Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.ink,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [shape] as the canvas draws it; a wavy line for null. In the colour and size
/// of the icons around it unless given.
class ShapeIcon extends StatelessWidget {
  const ShapeIcon({super.key, required this.shape, this.size, this.color});

  final CanvasShape? shape;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(size ?? icon.size ?? 24),
      painter: _ShapeIconPainter(shape, color ?? icon.color ?? AppColors.ink),
    );
  }
}

class _ShapeIconPainter extends CustomPainter {
  const _ShapeIconPainter(this.shape, this.color);

  final CanvasShape? shape;
  final Color color;

  /// The icon is drawn 100 units wide.
  static const double _width = 8;

  /// Where the finger would go down and lift.
  static (Offset, Offset) _drag(CanvasShape shape) => switch (shape) {
    CanvasShape.line ||
    CanvasShape.arrow => (const Offset(12, 88), const Offset(88, 12)),
    CanvasShape.rectangle ||
    CanvasShape.rounded ||
    CanvasShape.ellipse => (const Offset(6, 21), const Offset(94, 79)),
    CanvasShape.square => (const Offset(12, 12), const Offset(88, 88)),
    CanvasShape.circle => (const Offset(8, 8), const Offset(92, 92)),
    CanvasShape.hexagon => (const Offset(12, 7), const Offset(88, 93)),
    CanvasShape.bubble => (const Offset(6, 14), const Offset(94, 94)),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final Path path;
    if (shape case final shape?) {
      final (from, to) = _drag(shape);
      path = shapePath(shapePoints(shape, from, to, width: _width)!);
    } else {
      path = Path()
        ..moveTo(8, 62)
        ..cubicTo(24, 2, 40, 20, 50, 50)
        ..cubicTo(60, 80, 76, 98, 92, 38);
    }
    canvas
      ..save()
      ..scale(size.width / 100)
      ..drawPath(path, shapePaint(StrokeTool.pen, color, _width))
      ..restore();
  }

  @override
  bool shouldRepaint(_ShapeIconPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.color != color;
}
