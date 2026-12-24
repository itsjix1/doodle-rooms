import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../application/canvas_controller.dart';
import '../domain/board_pixels.dart';
import 'canvas_cover.dart';
import 'canvas_painter.dart';
import 'ink_cache.dart';

/// Gives the eyedropper of [controller] pictures of the canvas as it is on the
/// screen, for as long as it is active.
///
/// Reading pixels back takes a while, so a picture is made once, and again only
/// after something changed, with a [pause] in between. Moving the finger needs
/// none. The ink comes from the images [cache] has anyway.
class EyedropperPictures {
  EyedropperPictures({
    required this.controller,
    required this.cache,
    required this.pixelRatio,
    required this.paperColor,
    this.cover,
  }) {
    _changes.addListener(_changed);
    _changed();
  }

  final CanvasController controller;
  final InkCache cache;
  final double pixelRatio;
  final ui.Color paperColor;
  final CanvasCover? cover;

  /// Shortest time from one picture to the next.
  static const Duration pause = Duration(milliseconds: 250);

  late final Listenable _changes = Listenable.merge([
    controller,
    controller.paintSignal,
    cache,
    cover?.changes,
  ]);

  Timer? _timer;
  bool _isTaking = false;
  bool _isStale = false;
  bool _isDisposed = false;

  /// Pictures made so far, by all of them.
  @visibleForTesting
  static int taken = 0;

  void _changed() {
    _isStale = true;
    final shown = controller.eyedropper.pixels;
    if (shown != null && !identical(shown.viewport, controller.viewport)) {
      controller.eyedropper.show(null);
    }
    // Not right now: this may be in the middle of a frame.
    if (!_isTaking) _timer ??= Timer(Duration.zero, _take);
  }

  Future<void> _take() async {
    _timer = null;
    if (_isDisposed || controller.viewport.size.isEmpty) return;
    _isStale = false;
    _isTaking = true;
    BoardPixels? pixels;
    try {
      pixels = await _picture();
    } on Object catch (error) {
      debugPrint('No picture for the eyedropper: $error');
    }
    _isTaking = false;
    if (_isDisposed) return;
    final eyedropper = controller.eyedropper;
    if (pixels != null) {
      if (identical(pixels.viewport, controller.viewport)) {
        eyedropper.show(pixels);
      }
    } else if (eyedropper.pixels == null) {
      eyedropper.cancel();
    }
    if (_isDisposed) return;
    _timer = Timer(pause, () {
      _timer = null;
      if (_isStale) _take();
    });
  }

  Future<BoardPixels> _picture() async {
    taken++;
    final viewport = controller.viewport;
    final size = viewport.size;
    final width = (size.width * pixelRatio).ceil();
    final height = (size.height * pixelRatio).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(pixelRatio);
    CanvasPainter(
      controller: controller,
      cache: cache,
      devicePixelRatio: pixelRatio,
      paperColor: paperColor,
    ).paint(canvas, size);
    cover?.paint(canvas, viewport);
    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(width, height);
      final data = await image.toByteData();
      return BoardPixels(
        rgba: data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        width: width,
        height: height,
        pixelRatio: pixelRatio,
        viewport: viewport,
      );
    } finally {
      picture.dispose();
      image?.dispose();
    }
  }

  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    _changes.removeListener(_changed);
  }
}
