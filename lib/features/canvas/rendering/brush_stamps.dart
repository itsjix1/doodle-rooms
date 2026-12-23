import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

const int _mask = 0xFFFFFFFF;

/// Random numbers that are the same on every device, any of them in any order.
/// All steps are on 32 bits: Dart's integers have more.
abstract final class BrushRandom {
  /// Seed of a stroke that starts at ([x], [y]): the first point is the only
  /// one that does not change while drawing.
  static int seedOf(double x, double y) =>
      ((_tenths(x) * 73856093) & _mask) ^ ((_tenths(y) * 19349663) & _mask);

  static int _tenths(double value) => (value * 10 + 0.5).floor();

  /// The number at [index] (from 0) of the sequence of [seed], from 0 to 1.
  static double at(int seed, int index) {
    final a = (seed + (index + 1) * 0x6D2B79F5) & _mask;
    var t = _multiply(a ^ (a >> 15), a | 1);
    t ^= (t + _multiply(t ^ (t >> 7), t | 61)) & _mask;
    return (t ^ (t >> 14)) / 4294967296;
  }

  static int _multiply(int a, int b) => (a * b) & _mask;
}

/// The pictures that some brushes repeat along the line.
enum BrushStamp {
  spray(seed: 11),
  pencil(seed: 29);

  const BrushStamp({required this.seed});

  final int seed;

  /// Pixels of a side.
  static const int side = 128;

  /// How opaque each pixel is, from 0 to 1, row by row.
  Float32List alphas() {
    var drawn = 0;
    double random() => BrushRandom.at(seed, drawn++);

    // Smooth noise on a coarse grid, for the blotches of the pencil.
    const cells = 17;
    final grid = [for (var i = 0; i < cells * cells; i++) random()];
    double noise(double u, double v) {
      final x = u * (cells - 1);
      final y = v * (cells - 1);
      final i = math.min(cells - 2, x.floor());
      final j = math.min(cells - 2, y.floor());
      final f = x - i;
      final g = y - j;
      return (grid[j * cells + i] * (1 - f) + grid[j * cells + i + 1] * f) *
              (1 - g) +
          (grid[(j + 1) * cells + i] * (1 - f) +
                  grid[(j + 1) * cells + i + 1] * f) *
              g;
    }

    final result = Float32List(side * side);
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final u = (x + 0.5) / side;
        final v = (y + 0.5) / side;
        final distance =
            math.sqrt((u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5)) * 2;
        if (distance >= 1) continue;
        final double alpha;
        switch (this) {
          case spray:
            final density = math.pow(1 - distance, 1.4) * 0.8;
            alpha = random() < density ? 0.35 + 0.65 * random() : 0;
          case pencil:
            final edge = math.min(1, (1 - distance) * 2.6);
            alpha =
                edge *
                math.max(0, noise(u, v) * 1.9 - 0.55) *
                (0.55 + 0.45 * random());
        }
        result[y * side + x] = math.min(1, alpha);
      }
    }
    return result;
  }
}

/// The stamps as images, made once for the whole app.
abstract final class BrushStamps {
  static final Map<BrushStamp, ui.Image> _images = {};
  static Future<void>? _loading;

  static final ValueNotifier<bool> _ready = ValueNotifier(false);

  /// Fires when the stamps are there. What was painted before then has plain
  /// lines in place of the brushes that need them.
  static ValueListenable<bool> get ready => _ready;

  /// The image of [stamp]: white, as opaque as the stamp. Null until [load] is
  /// done.
  static ui.Image? of(BrushStamp stamp) => _images[stamp];

  /// Makes the stamps. Never fails; when it did not work, [ready] stays false
  /// and the next call tries again.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      for (final stamp in BrushStamp.values) {
        _images[stamp] ??= await _image(stamp);
      }
      _ready.value = true;
    } on Object catch (error) {
      debugPrint('Brush stamps: $error');
      _loading = null;
    }
  }

  static Future<ui.Image> _image(BrushStamp stamp) {
    final pixels = Uint8List(BrushStamp.side * BrushStamp.side * 4);
    for (final (i, alpha) in stamp.alphas().indexed) {
      // White with premultiplied alpha.
      pixels.fillRange(i * 4, i * 4 + 4, (alpha * 255).round());
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      BrushStamp.side,
      BrushStamp.side,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  /// Forgets the stamps, as before [load].
  @visibleForTesting
  static void reset() {
    _images.clear();
    _loading = null;
    _ready.value = false;
  }
}
