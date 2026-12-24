import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../domain/canvas_space.dart';

/// What lies over a drawing and belongs to the picture, like the photos of a
/// scrapbook. Equal ones paint the same things.
abstract interface class CanvasCover {
  /// Tells when it looks different.
  Listenable get changes;

  /// Paints it as it is on the screen, without anything that is not part of the
  /// picture.
  void paint(Canvas canvas, CanvasViewport viewport);
}
