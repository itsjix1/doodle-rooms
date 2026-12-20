import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../canvas/domain/canvas_space.dart';
import '../../canvas/domain/stroke.dart';
import '../../canvas/rendering/stroke_geometry.dart';
import '../domain/board_item.dart';
import 'item_painting.dart';

/// Pixels per logical unit in an exported picture (1620 x 2160 pixels).
const double kExportScale = 1.5;

/// Renders a scrapbook (paper, drawing, then the items from back to front)
/// into a PNG. [loadImage] gives the picture of an image item, at most the
/// given number of pixels on its long side; it is disposed here, and null
/// leaves an empty frame.
Future<Uint8List> renderScrapbookPng({
  required List<Stroke> strokes,
  required List<BoardItem> items,
  required Future<ui.Image?> Function(String path, int maxSide) loadImage,
  double scale = kExportScale,
}) async {
  final images = <String, ui.Image>{};
  final painting = ItemPainting();
  ui.Image? result;
  try {
    for (final item in items) {
      if (item.content case ImageContent(:final path)) {
        // As sharp as it shows, so a full board fits in memory.
        final side = kImageBaseSide * item.transform.scale * scale;
        final image = await loadImage(path, side.ceil());
        if (image != null) images[path] = image;
      }
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    canvas
      ..clipRect(CanvasSpace.bounds)
      ..drawRect(
        CanvasSpace.bounds,
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      )
      // Its own layer, so the eraser clears ink and not the paper.
      ..saveLayer(CanvasSpace.bounds, ui.Paint());
    final busy = Stopwatch()..start();
    for (final stroke in strokes) {
      // Thousands of outlines take a while: let frames through in between.
      if (busy.elapsedMilliseconds >= 8) {
        await Future<void>.delayed(Duration.zero);
        busy.reset();
      }
      canvas.drawPath(
        strokePath(stroke),
        strokePaint(stroke.tool, stroke.color),
      );
    }
    canvas.restore();
    for (final item in items) {
      painting.paint(
        canvas,
        item.content,
        item.transform,
        image: switch (item.content) {
          ImageContent(:final path) => images[path],
          NoteContent() => null,
        },
      );
    }

    final picture = recorder.endRecording();
    try {
      result = await picture.toImage(
        (CanvasSpace.width * scale).round(),
        (CanvasSpace.height * scale).round(),
      );
    } finally {
      picture.dispose();
    }
    final data = await result.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    result?.dispose();
    painting.clear();
    for (final image in images.values) {
      image.dispose();
    }
  }
}
