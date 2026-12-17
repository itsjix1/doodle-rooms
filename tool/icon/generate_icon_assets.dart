// Builds the launcher icon inputs from assets/icon/app_icon.png and renders
// previews of the result. The source image is never modified.
//
//   dart run tool/icon/generate_icon_assets.dart
//   dart run flutter_launcher_icons
//
// Outputs:
//   assets/icon/app_icon_cropped.png     Full-bleed opaque icon (iOS and
//       legacy Android).
//   assets/icon/app_icon_foreground.png  Android adaptive foreground: the
//       cropped icon scaled to the visible 72dp of the 108dp layer.
//   flutter_launcher_icons.yaml          adaptive_icon_background is set to
//       the cropped icon's average edge color.
//   build/icon_preview/*.png             The adaptive icon under circle and
//       rounded-square masks at 512 and 48 px (git-ignored).

import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

const sourcePath = 'assets/icon/app_icon.png';
const croppedPath = 'assets/icon/app_icon_cropped.png';
const foregroundPath = 'assets/icon/app_icon_foreground.png';
const configPath = 'flutter_launcher_icons.yaml';
const previewDir = 'build/icon_preview';

/// Crop box in source pixels: left, top, right, bottom (exclusive).
const crop = (left: 230, top: 330, right: 1090, bottom: 1190);

const iconSize = 1024;

/// Android shows the centered 72dp of the 108dp adaptive layers.
const visibleFraction = 72 / 108;

void main() {
  final source = img.decodePng(File(sourcePath).readAsBytesSync());
  if (source == null) {
    stderr.writeln('Could not read $sourcePath');
    exit(1);
  }

  final cropped = buildCropped(source);
  File(croppedPath).writeAsBytesSync(img.encodePng(cropped));
  stdout.writeln('Wrote $croppedPath');

  final background = averageEdgeColor(cropped);
  final hex = toHex(background);
  stdout.writeln('Adaptive background: $hex');
  updateConfigBackground(hex);

  final foreground = buildForeground(cropped);
  File(foregroundPath).writeAsBytesSync(img.encodePng(foreground));
  stdout.writeln('Wrote $foregroundPath');

  writePreviews(foreground, background);
}

/// The crop box resized to [iconSize], with no alpha channel.
img.Image buildCropped(img.Image source) {
  final box = img.copyCrop(
    source.convert(numChannels: 3),
    x: crop.left,
    y: crop.top,
    width: crop.right - crop.left,
    height: crop.bottom - crop.top,
  );
  return img.copyResize(
    box,
    width: iconSize,
    height: iconSize,
    interpolation: img.Interpolation.cubic,
  );
}

/// Average color of the one-pixel border of [image].
img.ColorRgb8 averageEdgeColor(img.Image image) {
  var r = 0, g = 0, b = 0, n = 0;
  for (final p in image) {
    final onEdge =
        p.x == 0 ||
        p.y == 0 ||
        p.x == image.width - 1 ||
        p.y == image.height - 1;
    if (!onEdge) continue;
    r += p.r.toInt();
    g += p.g.toInt();
    b += p.b.toInt();
    n++;
  }
  return img.ColorRgb8((r / n).round(), (g / n).round(), (b / n).round());
}

String toHex(img.Color c) =>
    '#${[c.r, c.g, c.b].map((v) => v.toInt().toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';

void updateConfigBackground(String hex) {
  final file = File(configPath);
  final updated = file.readAsStringSync().replaceAll(
    RegExp(r'adaptive_icon_background: "#[0-9A-Fa-f]{6}"'),
    'adaptive_icon_background: "$hex"',
  );
  file.writeAsStringSync(updated);
  stdout.writeln('Updated $configPath');
}

/// Transparent [iconSize] canvas with [cropped] scaled to the visible area
/// and centered, so the launcher shows the same framing as the crop.
img.Image buildForeground(img.Image cropped) {
  final side = (iconSize * visibleFraction).round();
  final scaled = img.copyResize(
    cropped,
    width: side,
    height: side,
    interpolation: img.Interpolation.cubic,
  );
  final canvas = img.Image(width: iconSize, height: iconSize, numChannels: 4);
  final offset = (iconSize - side) ~/ 2;
  for (final p in scaled) {
    canvas.setPixelRgba(p.x + offset, p.y + offset, p.r, p.g, p.b, 255);
  }
  return canvas;
}

void writePreviews(img.Image foreground, img.Color background) {
  Directory(previewDir).createSync(recursive: true);
  for (final size in [512, 48]) {
    // What the launcher draws: background plus foreground, cropped to the
    // visible 72dp of the 108dp layer, then masked.
    final layer = img.Image(width: size, height: size, numChannels: 4);
    img.fill(layer, color: background);
    final visible = (foreground.width * visibleFraction).round();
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

/// Source-over blend of [src] onto opaque [dst] (straight alpha).
void blendOver(img.Pixel dst, img.Pixel src) {
  final a = src.a / 255;
  dst
    ..r = (src.r * a + dst.r * (1 - a)).round()
    ..g = (src.g * a + dst.g * (1 - a)).round()
    ..b = (src.b * a + dst.b * (1 - a)).round();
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
