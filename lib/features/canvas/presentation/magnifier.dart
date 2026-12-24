import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../application/eyedropper.dart';

/// Radius of the circle that shows what is under the finger, with its ring.
const double kMagnifierRadius = 54;

/// What a finger covers around the point it touches.
const double _finger = 26;

/// Space to the edges of the canvas.
const double _margin = 4;

/// The middle of the magnifier for a finger at [finger]: above it, and beside it
/// where there is no room above. Always inside [size].
Offset magnifierCenter(Offset finger, Size size) {
  const edge = kMagnifierRadius + _margin;
  double within(double value, double length) =>
      length < 2 * edge ? length / 2 : value.clamp(edge, length - edge);

  const apart = kMagnifierRadius + _finger;
  final y = within(finger.dy - apart - 8, size.height);
  var x = within(finger.dx, size.width);
  final down = (finger.dy - y).abs();
  if (down < apart) {
    // Towards the side with more room.
    final aside = math.sqrt(apart * apart - down * down);
    final side = finger.dx < size.width / 2 ? 1 : -1;
    final next = finger.dx + side * aside;
    if ((next - finger.dx).abs() > (x - finger.dx).abs()) {
      x = within(next, size.width);
    }
  }
  return Offset(x, y);
}

/// Paints the magnifier of [eyedropper]: the pixels around the one that would be
/// picked, that one marked, and a ring in its colour.
class MagnifierPainter extends CustomPainter {
  MagnifierPainter(this.eyedropper) : super(repaint: eyedropper);

  final Eyedropper eyedropper;

  /// Squares in a row. Odd, for one in the middle.
  static const int _cells = 13;
  static const double _ring = 9;

  @override
  void paint(Canvas canvas, Size size) {
    final finger = eyedropper.position;
    if (finger == null) return;
    final center = magnifierCenter(finger, size);
    final circle = Rect.fromCircle(center: center, radius: kMagnifierRadius);
    canvas.drawCircle(
      center + const Offset(0, 2),
      kMagnifierRadius,
      Paint()
        ..color = const Color(0x591E1E24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      center,
      kMagnifierRadius,
      Paint()..color = AppColors.white,
    );

    final pixels = eyedropper.pixels;
    if (pixels == null) return;
    final middle = pixels.pixelAt(finger);
    final glass = circle.deflate(_ring);
    final cell = glass.width / _cells;
    // On a sharp screen every other pixel, to see more of the drawing.
    final step = math.max(1, (pixels.pixelRatio / 2).round());
    canvas
      ..save()
      ..clipPath(Path()..addOval(glass));
    final paint = Paint()..isAntiAlias = false;
    for (var row = 0; row < _cells; row++) {
      for (var column = 0; column < _cells; column++) {
        paint.color =
            pixels.colorOf(
              middle.x + (column - _cells ~/ 2) * step,
              middle.y + (row - _cells ~/ 2) * step,
            ) ??
            AppColors.outline;
        canvas.drawRect(
          Rect.fromLTWH(
            glass.left + column * cell,
            glass.top + row * cell,
            cell + 0.5,
            cell + 0.5,
          ),
          paint,
        );
      }
    }
    canvas.restore();

    final mark = Rect.fromCenter(center: center, width: cell, height: cell);
    final line = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRect(
        mark.inflate(2),
        line
          ..color = AppColors.white
          ..strokeWidth = 2,
      )
      ..drawRect(
        mark.inflate(0.75),
        line
          ..color = AppColors.ink
          ..strokeWidth = 1.5,
      )
      // The ring: the colour between two lines that stand out from any.
      ..drawCircle(
        center,
        kMagnifierRadius - _ring / 2,
        line
          ..color = eyedropper.color!
          ..strokeWidth = _ring,
      )
      ..drawCircle(
        center,
        kMagnifierRadius - _ring,
        line
          ..color = AppColors.white
          ..strokeWidth = 1.5,
      )
      ..drawCircle(
        center,
        kMagnifierRadius,
        line
          ..color = AppColors.ink
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(MagnifierPainter oldDelegate) =>
      oldDelegate.eyedropper != eyedropper;
}
