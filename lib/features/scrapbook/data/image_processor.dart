import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../domain/board_item.dart';

/// Largest file the bucket takes.
const int kMaxImageBytes = 2 * 1024 * 1024;

/// A picture ready to upload: upright, at most [kMaxImageSide] pixels on its
/// long side, JPEG, and without any metadata.
class ProcessedImage {
  const ProcessedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

/// The file is not a picture this device can read.
class UnreadableImageException implements Exception {
  const UnreadableImageException([this.cause]);

  final Object? cause;

  @override
  String toString() => 'UnreadableImageException(cause: $cause)';
}

typedef ImageProcessor = Future<ProcessedImage> Function(Uint8List source);

/// Prepares a photo for a scrapbook.
///
/// The photo is decoded by the engine (which reads every format the device
/// knows, HEIC included, and turns the picture upright), drawn smaller on a
/// white background, and encoded again from the bare pixels. Nothing of the
/// original file is copied, so EXIF, GPS position, camera data, colour
/// profiles, comments and embedded thumbnails cannot get into the result.
Future<ProcessedImage> processImage(
  Uint8List source, {
  int maxBytes = kMaxImageBytes,
}) async {
  final _Pixels pixels;
  try {
    pixels = await _decode(source);
  } on Object catch (error) {
    throw UnreadableImageException(error);
  }
  final bytes = await compute(_encode, (pixels, maxBytes));
  return ProcessedImage(
    bytes: bytes,
    width: pixels.width,
    height: pixels.height,
  );
}

typedef _Pixels = ({Uint8List rgba, int width, int height});

Future<_Pixels> _decode(Uint8List source) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(source);
  ui.Codec? codec;
  ui.Image? decoded;
  ui.Image? drawn;
  try {
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final (w, h) = fitImage(width, height);
        return ui.TargetImageSize(width: w, height: h);
      },
    );
    decoded = (await codec.getNextFrame()).image;

    // Draws it once more: at the final size whatever the codec did, and on
    // white, since JPEG has no transparency.
    final (width, height) = fitImage(decoded.width, decoded.height);
    final recorder = ui.PictureRecorder();
    final target = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    ui.Canvas(recorder, target)
      ..drawRect(target, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
      ..drawImageRect(
        decoded,
        ui.Rect.fromLTWH(
          0,
          0,
          decoded.width.toDouble(),
          decoded.height.toDouble(),
        ),
        target,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    try {
      drawn = await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
    final data = await drawn.toByteData();
    return (
      rgba: data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      width: width,
      height: height,
    );
  } finally {
    drawn?.dispose();
    decoded?.dispose();
    codec?.dispose();
  }
}

/// [width] x [height] made to fit [kMaxImageSide]; never enlarged.
(int, int) fitImage(int width, int height) {
  final longSide = math.max(width, height);
  if (longSide <= kMaxImageSide) return (width, height);
  final ratio = kMaxImageSide / longSide;
  return (
    math.max(1, (width * ratio).round()),
    math.max(1, (height * ratio).round()),
  );
}

/// Runs in a background isolate. Quality 80, less only when a very busy
/// picture would not fit the bucket.
Uint8List _encode((_Pixels, int) input) {
  final (pixels, maxBytes) = input;
  final image = img.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgba.buffer,
    bytesOffset: pixels.rgba.offsetInBytes,
    numChannels: 4,
  );
  late Uint8List bytes;
  for (final quality in const [80, 70, 60, 45, 30]) {
    bytes = img.encodeJpg(image, quality: quality);
    if (bytes.length <= maxBytes) break;
  }
  return bytes;
}
