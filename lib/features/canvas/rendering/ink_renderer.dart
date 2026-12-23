import 'dart:async';
import 'dart:ui';

import '../domain/canvas_space.dart';
import '../domain/stroke.dart';
import '../domain/stroke_brush.dart';
import 'brush_stamps.dart';
import 'ink_frame.dart';
import 'stroke_painting.dart';

/// Whether [strokes] take too long to paint at [scale] pixels per logical unit
/// to do it in one frame, or in every frame. Only brushes with stamps or soft
/// edges can.
bool isHeavyInk(List<Stroke> strokes, double scale) =>
    estimateInk(
      strokes.where((s) => StrokeBrush.byId(s.brush)?.followsLine ?? false),
      scale,
    ) >
    InkBudget.framePixels / 2;

/// Paints [strokes] into an image of [frame] bit by bit, with other frames in
/// between. One such image is made at a time. Null when [isWanted] says no on
/// the way.
Future<Image?> renderInk(
  List<Stroke> strokes,
  InkFrame frame, {
  bool Function()? isWanted,
}) {
  final result = _last.then((_) => _renderInk(strokes, frame, isWanted));
  _last = result.then((_) {}, onError: (_) {});
  return result;
}

Future<void> _last = Future.value();

Future<Image?> _renderInk(
  List<Stroke> strokes,
  InkFrame frame,
  bool Function()? isWanted,
) async {
  if (strokes.any(needsStamps)) await BrushStamps.load();
  Image? image;
  final cursor = InkCursor();
  do {
    if (isWanted != null && !isWanted()) {
      image?.dispose();
      return null;
    }
    final below = image;
    image = await frame.paintedImage(
      below,
      (canvas) => paintStrokes(
        canvas,
        strokes,
        cursor,
        scale: frame.scale,
        budget: InkBudget(),
        region: frame.region,
      ),
    );
    below?.dispose();
  } while (cursor.stroke < strokes.length);
  return image;
}

/// Paints [strokes] on [canvas], in logical units and scaled by [scale], for a
/// picture that is made in the background. Returns an image to dispose once
/// the picture is made, if it needed one.
Future<Image?> paintInk(
  Canvas canvas,
  List<Stroke> strokes, {
  required double scale,
}) async {
  if (strokes.any(needsStamps)) await BrushStamps.load();
  if (isHeavyInk(strokes, scale)) {
    final frame = InkFrame(CanvasSpace.bounds, scale);
    final image = await renderInk(strokes, frame);
    frame.draw(canvas, image!, frame.region);
    return image;
  }
  final busy = Stopwatch()..start();
  for (final stroke in strokes) {
    // Thousands of outlines take a while: let frames through in between.
    if (busy.elapsedMilliseconds >= 8) {
      await Future<void>.delayed(Duration.zero);
      busy.reset();
    }
    paintStroke(canvas, stroke);
  }
  return null;
}
