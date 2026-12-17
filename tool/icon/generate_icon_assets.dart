// Builds the launcher icon inputs from assets/icon/app_icon.png and renders
// previews of the result. The source image is never modified.
//
//   dart run tool/icon/generate_icon_assets.dart
//   dart run flutter_launcher_icons
//
// Outputs:
//   assets/icon/app_icon_foreground.png  Android adaptive foreground: the
//       artwork scaled into the adaptive safe zone on a transparent canvas.
//   build/icon_preview/*.png             The final icon under circle and
//       rounded-square masks at 512 and 48 px (git-ignored).

import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

const sourcePath = 'assets/icon/app_icon.png';
const foregroundPath = 'assets/icon/app_icon_foreground.png';
const previewDir = 'build/icon_preview';

/// Adaptive icon background; keep in sync with
/// `adaptive_icon_background` in flutter_launcher_icons.yaml.
final background = img.ColorRgba8(0xFC, 0xE3, 0xAF, 0xFF);

/// Android draws a 108dp foreground and guarantees only the centered 66dp
/// circle survives every mask. The artwork is fitted inside that circle.
const safeZone = 66 / 108;

/// Pixels this close to [background] (per channel) count as background when
/// finding the artwork bounds.
const backgroundTolerance = 40;

const foregroundSize = 1024;

void main() {
  final source = img.decodePng(File(sourcePath).readAsBytesSync());
  if (source == null) {
    stderr.writeln('Could not read $sourcePath');
    exit(1);
  }
  final art = source.convert(numChannels: 4);

  final foreground = buildForeground(art);
  File(foregroundPath).writeAsBytesSync(img.encodePng(foreground));
  stdout.writeln('Wrote $foregroundPath');

  writePreviews(foreground);
}

/// Makes the flat background around the artwork transparent, crops to the
/// artwork, and centers it so every visible pixel lies inside the safe-zone
/// circle.
img.Image buildForeground(img.Image art) {
  final cutout = knockOutBackground(art);
  final bounds = contentBounds(cutout);
  stdout.writeln(
    'Artwork bounds: ${bounds.left},${bounds.top} '
    '${bounds.width}x${bounds.height} of ${art.width}x${art.height}',
  );

  final cropped = img.copyCrop(
    cutout,
    x: bounds.left,
    y: bounds.top,
    width: bounds.width,
    height: bounds.height,
  );

  // Farthest visible pixel from the center, so a shape with rounded corners
  // is not shrunk more than needed.
  final cx = cropped.width / 2, cy = cropped.height / 2;
  var radius = 0.0;
  for (final p in cropped) {
    if (p.a < visibleAlpha) continue;
    final dx = (p.x + 0.5 - cx).abs() + 0.5;
    final dy = (p.y + 0.5 - cy).abs() + 0.5;
    radius = math.max(radius, math.sqrt(dx * dx + dy * dy));
  }
  final scale = foregroundSize * safeZone / 2 / radius;
  stdout.writeln(
    'Scale ${scale.toStringAsFixed(3)}: artwork is '
    '${(cropped.width * scale).round()}px wide on a ${foregroundSize}px canvas',
  );

  final scaled = img.copyResize(
    cropped,
    width: (cropped.width * scale).round(),
    height: (cropped.height * scale).round(),
    interpolation: img.Interpolation.cubic,
  );

  final canvas = transparentCanvas(foregroundSize);
  final dx = (foregroundSize - scaled.width) ~/ 2;
  final dy = (foregroundSize - scaled.height) ~/ 2;
  for (final p in scaled) {
    canvas.setPixelRgba(p.x + dx, p.y + dy, p.r, p.g, p.b, p.a);
  }
  return canvas;
}

/// Alpha at or above which a pixel counts as visible artwork.
const visibleAlpha = 16;

/// Transparent image whose color channels hold [background], so resizing
/// never pulls dark fringes into the edges.
img.Image transparentCanvas(int size) {
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  for (final p in canvas) {
    p
      ..r = background.r
      ..g = background.g
      ..b = background.b
      ..a = 0;
  }
  return canvas;
}

({int left, int top, int width, int height}) contentBounds(img.Image image) {
  var left = image.width, top = image.height, right = -1, bottom = -1;
  for (final p in image) {
    if (p.a < visibleAlpha) continue;
    left = math.min(left, p.x);
    top = math.min(top, p.y);
    right = math.max(right, p.x);
    bottom = math.max(bottom, p.y);
  }
  if (right < 0) {
    return (left: 0, top: 0, width: image.width, height: image.height);
  }
  return (
    left: left,
    top: top,
    width: right - left + 1,
    height: bottom - top + 1,
  );
}

int colorDistance(img.Pixel p) => math
    .max(
      (p.r - background.r).abs(),
      math.max((p.g - background.g).abs(), (p.b - background.b).abs()),
    )
    .toInt();

/// Returns a copy of [art] where background-colored pixels connected to the
/// image border are transparent. Colors inside the artwork are untouched
/// even when they are close to the background. Pixels near the tolerance
/// keep partial alpha so the soft edge blends into the adaptive background.
img.Image knockOutBackground(img.Image art) {
  final out = art.clone();
  final w = art.width, h = art.height;
  final seen = List<bool>.filled(w * h, false);
  final queue = <int>[];

  void visit(int x, int y) {
    final i = y * w + x;
    if (seen[i]) return;
    if (colorDistance(art.getPixel(x, y)) > backgroundTolerance) return;
    seen[i] = true;
    queue.add(i);
  }

  for (var x = 0; x < w; x++) {
    visit(x, 0);
    visit(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    visit(0, y);
    visit(w - 1, y);
  }
  for (var head = 0; head < queue.length; head++) {
    final x = queue[head] % w, y = queue[head] ~/ w;
    if (x > 0) visit(x - 1, y);
    if (x < w - 1) visit(x + 1, y);
    if (y > 0) visit(x, y - 1);
    if (y < h - 1) visit(x, y + 1);
  }

  const solid = backgroundTolerance ~/ 2;
  for (final i in queue) {
    final p = out.getPixel(i % w, i ~/ w);
    final distance = colorDistance(p);
    final alpha = distance <= solid
        ? 0
        : (255 * (distance - solid) / (backgroundTolerance - solid)).round();
    p.a = math.min(p.a.toInt(), alpha);
    if (alpha == 0) {
      p
        ..r = background.r
        ..g = background.g
        ..b = background.b;
    }
  }
  return out;
}

/// Source-over blend of [src] onto opaque [dst] (straight alpha).
void blendOver(img.Pixel dst, img.Pixel src) {
  final a = src.a / 255;
  dst
    ..r = (src.r * a + dst.r * (1 - a)).round()
    ..g = (src.g * a + dst.g * (1 - a)).round()
    ..b = (src.b * a + dst.b * (1 - a)).round();
}

void writePreviews(img.Image foreground) {
  Directory(previewDir).createSync(recursive: true);
  for (final size in [512, 48]) {
    // What the launcher draws: background plus foreground, cropped to the
    // visible 72dp of the 108dp layer, then masked.
    final layer = img.Image(width: size, height: size, numChannels: 4);
    img.fill(layer, color: background);
    final visible = (foreground.width * 72 / 108).round();
    final inset = (foreground.width - visible) ~/ 2;
    final shown = img.copyResize(
      img.copyCrop(
        foreground,
        x: inset,
        y: inset,
        width: visible,
        height: visible,
      ),
      width: size,
      height: size,
      interpolation: img.Interpolation.average,
    );
    for (final p in shown) {
      blendOver(layer.getPixel(p.x, p.y), p);
    }

    for (final mask in ['circle', 'squircle']) {
      final out = applyMask(layer, mask == 'circle' ? circleMask : roundedMask);
      final path = '$previewDir/icon_${mask}_$size.png';
      File(path).writeAsBytesSync(img.encodePng(out));
      stdout.writeln('Wrote $path');
    }
  }
}

typedef Mask = double Function(double x, double y);

/// Coverage of a centered circle at normalized coordinates in [-1, 1].
double circleMask(double x, double y) => math.sqrt(x * x + y * y) <= 1 ? 1 : 0;

/// Rounded square with a corner radius of 30% of the side, close to the
/// shape most Android launchers use.
double roundedMask(double x, double y) {
  const r = 0.6;
  final dx = math.max(x.abs() - (1 - r), 0.0);
  final dy = math.max(y.abs() - (1 - r), 0.0);
  return dx * dx + dy * dy <= r * r ? 1 : 0;
}

/// Applies [mask] with 4x4 supersampling for smooth edges, on a transparent
/// canvas.
img.Image applyMask(img.Image layer, Mask mask) {
  final size = layer.width;
  final out = img.Image(width: size, height: size, numChannels: 4);
  const samples = 4;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      var covered = 0.0;
      for (var sy = 0; sy < samples; sy++) {
        for (var sx = 0; sx < samples; sx++) {
          final nx = (x + (sx + 0.5) / samples) / size * 2 - 1;
          final ny = (y + (sy + 0.5) / samples) / size * 2 - 1;
          covered += mask(nx, ny);
        }
      }
      final c = layer.getPixel(x, y);
      out.setPixelRgba(
        x,
        y,
        c.r,
        c.g,
        c.b,
        (c.a * covered / (samples * samples)).round(),
      );
    }
  }
  return out;
}
