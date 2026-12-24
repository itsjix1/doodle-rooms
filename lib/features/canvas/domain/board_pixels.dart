import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'canvas_space.dart';

/// What a canvas looked like at one moment, pixel by pixel.
class BoardPixels {
  BoardPixels({
    required this.rgba,
    required this.width,
    required this.height,
    required this.pixelRatio,
    required this.viewport,
  }) : assert(rgba.length == width * height * 4) {
    // Only pixels that are all paper: not the ones its edge goes through.
    final paper = viewport.canvasRect;
    _left = (paper.left * pixelRatio).ceil().clamp(0, width - 1);
    _top = (paper.top * pixelRatio).ceil().clamp(0, height - 1);
    _right = ((paper.right * pixelRatio).floor() - 1).clamp(_left, width - 1);
    _bottom = ((paper.bottom * pixelRatio).floor() - 1).clamp(_top, height - 1);
  }

  /// Four bytes for each pixel, row by row.
  final Uint8List rgba;
  final int width;
  final int height;

  /// Pixels in a unit of the screen.
  final double pixelRatio;

  /// How the canvas lay on the screen.
  final CanvasViewport viewport;

  late final int _left;
  late final int _top;
  late final int _right;
  late final int _bottom;

  /// The pixel under [position], in the units of the screen; the nearest one of
  /// the paper when that is next to it.
  math.Point<int> pixelAt(Offset position) => math.Point(
    (position.dx * pixelRatio).floor().clamp(_left, _right),
    (position.dy * pixelRatio).floor().clamp(_top, _bottom),
  );

  /// The colour of a pixel; null next to the paper.
  Color? colorOf(int x, int y) {
    if (x < _left || x > _right || y < _top || y > _bottom) return null;
    final i = (y * width + x) * 4;
    return Color.fromARGB(0xFF, rgba[i], rgba[i + 1], rgba[i + 2]);
  }

  Color colorAt(Offset position) {
    final pixel = pixelAt(position);
    return colorOf(pixel.x, pixel.y)!;
  }
}
