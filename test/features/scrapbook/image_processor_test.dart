import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:doodle_rooms/features/scrapbook/data/image_processor.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A photo as a phone makes it: camera data and GPS position in its EXIF
/// block. The left half is red, the right half blue (before [orientation]).
Uint8List _phonePhoto({int width = 80, int height = 40, int orientation = 1}) {
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel.x < width / 2 ? pixel.setRgb(220, 20, 20) : pixel.setRgb(20, 20, 220);
  }
  image.exif.imageIfd
    ..['Make'] = 'SecretCameraMaker'
    ..['Model'] = 'SecretPhone 9'
    ..['Software'] = 'SecretSoftware'
    ..orientation = orientation;
  image.exif.exifIfd['DateTimeOriginal'] = '2026:12:19 10:11:12';
  image.exif.gpsIfd.setGpsLocation(latitude: 24.7136, longitude: 46.6753);
  return img.encodeJpg(image, quality: 95);
}

/// The segments of a JPEG file before the picture data, by marker.
List<int> _markers(Uint8List jpeg) {
  expect(jpeg.sublist(0, 2), [0xFF, 0xD8], reason: 'a JPEG file');
  final markers = <int>[];
  var at = 2;
  while (at < jpeg.length) {
    expect(jpeg[at], 0xFF);
    final marker = jpeg[at + 1];
    markers.add(marker);
    if (marker == 0xDA) break;
    at += 2 + (jpeg[at + 2] << 8 | jpeg[at + 3]);
  }
  return markers;
}

bool _containsText(Uint8List bytes, String text) =>
    latin1.decode(bytes).contains(text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('metadata', () {
    test('GPS position, camera and every other EXIF field are gone', () async {
      final photo = _phonePhoto();

      // The photo really has what must not be uploaded.
      final before = img.decodeJpgExif(photo)!;
      expect(before.gpsIfd.gpsLatitude, closeTo(24.7136, 0.001));
      expect(before.gpsIfd.gpsLongitude, closeTo(46.6753, 0.001));
      expect(_containsText(photo, 'Exif'), isTrue);
      expect(_containsText(photo, 'SecretCameraMaker'), isTrue);

      final result = (await processImage(photo)).bytes;

      final after = img.decodeJpgExif(result);
      expect(after == null || after.gpsIfd.isEmpty, isTrue);
      expect(after == null || after.isEmpty, isTrue);
      for (final text in ['Exif', 'Secret', '2026:12:19', 'http', 'ICC_']) {
        expect(_containsText(result, text), isFalse, reason: text);
      }
      // Only JFIF (APP0) and picture segments: no EXIF or XMP (APP1), colour
      // profile (APP2), IPTC (APP13) or comment.
      final markers = _markers(result);
      expect(
        markers.where((m) => m > 0xE0 && m <= 0xEF || m == 0xFE),
        isEmpty,
        reason: 'markers: $markers',
      );
    });

    test('nothing appended to the file survives either', () async {
      final photo = Uint8List.fromList([
        ..._phonePhoto(),
        ...ascii.encode('GPS 24.7136 hidden trailer'),
      ]);
      final result = (await processImage(photo)).bytes;
      expect(_containsText(result, 'hidden trailer'), isFalse);
    });
  });

  test('a photo taken sideways is stored upright', () async {
    // Orientation 6: the camera was turned; the picture must be rotated a
    // quarter clockwise, so its left side ends up at the top.
    final result = await processImage(_phonePhoto(orientation: 6));

    expect((result.width, result.height), (40, 80));
    final image = img.decodeJpg(result.bytes)!;
    expect((image.width, image.height), (40, 80));
    final top = image.getPixel(20, 10);
    final bottom = image.getPixel(20, 70);
    expect(top.r, greaterThan(top.b), reason: 'red on top');
    expect(bottom.b, greaterThan(bottom.r), reason: 'blue below');
  });

  test('large photos get a long side of 1600 pixels', () async {
    final result = await processImage(_phonePhoto(width: 2400, height: 1200));

    expect((result.width, result.height), (1600, 800));
    final image = img.decodeJpg(result.bytes)!;
    expect((image.width, image.height), (1600, 800));
    expect(result.bytes.length, lessThan(kMaxImageBytes));
  });

  test('small photos are not enlarged', () async {
    final result = await processImage(_phonePhoto());
    expect((result.width, result.height), (80, 40));
  });

  test('transparent pictures get a white background', () async {
    final png = img.encodePng(img.Image(width: 8, height: 8, numChannels: 4));
    final result = await processImage(png);
    final pixel = img.decodeJpg(result.bytes)!.getPixel(4, 4);
    expect(pixel.r, greaterThan(250));
  });

  test('a very busy picture gets a lower quality to fit', () async {
    final random = math.Random(1);
    final noise = img.Image(width: 300, height: 300);
    for (final pixel in noise) {
      pixel.setRgb(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
      );
    }
    final source = img.encodeJpg(noise, quality: 100);
    final normal = await processImage(source);
    final limit = normal.bytes.length - 1000;
    final small = await processImage(source, maxBytes: limit);
    expect(small.bytes.length, lessThanOrEqualTo(limit));
  });

  test('a file that is not a picture is refused', () async {
    await expectLater(
      processImage(Uint8List.fromList(utf8.encode('not a picture'))),
      throwsA(isA<UnreadableImageException>()),
    );
    await expectLater(
      processImage(Uint8List(0)),
      throwsA(isA<UnreadableImageException>()),
    );
  });

  test('fitImage', () {
    expect(fitImage(4000, 3000), (1600, 1200));
    expect(fitImage(3000, 4000), (1200, 1600));
    expect(fitImage(20000, 2), (1600, 1));
    expect(fitImage(kMaxImageSide, 10), (kMaxImageSide, 10));
  });
}
