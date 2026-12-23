import 'dart:math' as math;
import 'dart:ui';

import '../domain/canvas_space.dart';

/// Longest side of an image, in pixels; well inside every GPU's texture limit.
const int _maxSide = 4096;

/// A part of the canvas as an image: which one, and how sharp. Images of equal
/// frames lie over each other pixel by pixel.
class InkFrame {
  factory InkFrame(Rect region, double pixelScale) {
    // Keep images within the size limit by lowering the resolution.
    final longest = math.max(region.width, region.height) * pixelScale;
    return InkFrame._(
      region,
      longest > _maxSide ? pixelScale * _maxSide / longest : pixelScale,
    );
  }

  const InkFrame._(this.region, this.scale);

  /// All of the canvas as it is on screen at zoom 1.
  factory InkFrame.whole(CanvasViewport viewport, double devicePixelRatio) =>
      InkFrame(
        Offset.zero & viewport.canvasSize,
        viewport.fitScale * devicePixelRatio,
      );

  /// The visible part of the canvas at full resolution.
  factory InkFrame.visible(CanvasViewport viewport, double devicePixelRatio) =>
      InkFrame(viewport.visibleLogicalRect, viewport.scale * devicePixelRatio);

  /// In logical units.
  final Rect region;

  /// Pixels per logical unit.
  final double scale;

  int get width => (region.width * scale).ceil();
  int get height => (region.height * scale).ceil();
  bool get isEmpty => region.isEmpty || width <= 0 || height <= 0;

  /// What [paint] draws in logical units, over [below].
  Image image(Image? below, void Function(Canvas canvas) paint) {
    final picture = _picture(below, paint);
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  /// Like [image], but it is painted when it is there: what follows it does
  /// not pile up.
  Future<Image> paintedImage(
    Image? below,
    void Function(Canvas canvas) paint,
  ) async {
    final picture = _picture(below, paint);
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  }

  Picture _picture(Image? below, void Function(Canvas canvas) paint) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    if (below != null) canvas.drawImage(below, Offset.zero, Paint());
    canvas
      ..scale(scale)
      ..translate(-region.left, -region.top);
    paint(canvas);
    return recorder.endRecording();
  }

  /// Draws an image of this frame into [target], the place of [region].
  void draw(Canvas canvas, Image image, Rect target, [Paint? paint]) =>
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, region.width * scale, region.height * scale),
        target,
        (paint ?? Paint())..filterQuality = FilterQuality.medium,
      );

  @override
  bool operator ==(Object other) =>
      other is InkFrame && other.region == region && other.scale == scale;

  @override
  int get hashCode => Object.hash(region, scale);
}
