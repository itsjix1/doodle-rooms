import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:doodle_rooms/features/canvas/rendering/stroke_painting.dart';

/// Pixels of a picture, four bytes each.
class InkPixels {
  InkPixels(this.bytes, this.width);

  final Uint8List bytes;
  final int width;

  static Future<InkPixels> of(
    ui.Size size,
    void Function(ui.Canvas canvas) paint,
  ) async {
    final recorder = ui.PictureRecorder();
    paint(
      ui.Canvas(recorder)
        ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.width.ceil(), size.height.ceil());
    picture.dispose();
    return ofImage(image);
  }

  static Future<InkPixels> ofImage(ui.Image image) async {
    final data = await image.toByteData();
    final pixels = InkPixels(data!.buffer.asUint8List(), image.width);
    image.dispose();
    return pixels;
  }

  /// How dark the pixel at [index] is, from 0 to 255.
  int darkness(int index) => 255 - bytes[index * 4 + 1];

  /// Sum of [darkness], in full pixels.
  double get ink {
    var sum = 0;
    for (var i = 0; i < bytes.length ~/ 4; i++) {
      sum += darkness(i);
    }
    return sum / 255;
  }

  /// The largest difference of a channel, leaving out the pixels within
  /// [radius] of [except].
  int differenceTo(
    InkPixels other, {
    ui.Offset except = ui.Offset.zero,
    double radius = -1,
  }) {
    var most = 0;
    for (var i = 0; i < bytes.length; i++) {
      final difference = (bytes[i] - other.bytes[i]).abs();
      if (difference <= most) continue;
      final pixel = i ~/ 4;
      final at = ui.Offset(
        pixel % width + 0.5,
        (pixel ~/ width).toDouble() + 0.5,
      );
      if ((at - except).distance <= radius) continue;
      most = math.max(most, difference);
    }
    return most;
  }

  /// Share of the pixels that differ by more than [by], counting only those
  /// that are [among] the ones to look at.
  double shareDifferent(
    InkPixels other, {
    required int by,
    bool Function(ui.Offset at)? among,
  }) {
    var count = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      if ((bytes[i + 1] - other.bytes[i + 1]).abs() <= by) continue;
      final pixel = i ~/ 4;
      final at = ui.Offset(
        pixel % width + 0.5,
        (pixel ~/ width).toDouble() + 0.5,
      );
      if (among == null || among(at)) count++;
    }
    return count / (bytes.length / 4);
  }
}

/// A canvas as it is on screen, frame by frame.
class InkScreen {
  InkScreen(
    this.controller, {
    this.size = const ui.Size(270, 360),
    InkBudget Function()? budget,
  }) : cache = budget == null ? InkCache() : InkCache(newBudget: budget) {
    controller.setViewportSize(size);
  }

  final CanvasController controller;
  final ui.Size size;
  final InkCache cache;

  late final CanvasPainter _painter = CanvasPainter(
    controller: controller,
    cache: cache,
    devicePixelRatio: 1,
  );

  /// Paints one frame.
  Future<InkPixels> frame() =>
      InkPixels.of(size, (canvas) => _painter.paint(canvas, size));

  /// Paints frames until nothing is left to do; returns the last one and how
  /// many there were before it.
  Future<(InkPixels, int)> settle() async {
    var frames = 0;
    do {
      _painter.paint(ui.Canvas(ui.PictureRecorder()), size);
      frames++;
    } while (cache.isBusy);
    return (await frame(), frames);
  }

  void dispose() {
    cache.dispose();
    controller.dispose();
  }
}
