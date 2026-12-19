import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/scrapbook/application/item_images.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:doodle_rooms/features/scrapbook/rendering/item_painting.dart';
import 'package:doodle_rooms/features/scrapbook/rendering/scrapbook_export.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../helpers/fake_scrapbook.dart';

const _id = '00000000-0000-4000-8000-000000000001';

BoardItem _photo(Offset center) => BoardItem(
  id: _id,
  authorId: 'user-1',
  content: const ImageContent(path: 'b/$_id.jpg', width: 400, height: 400),
  transform: ItemTransform(center: center),
  z: 1,
  version: 1,
);

Stroke _line(Color color, StrokeTool tool, List<double> points) =>
    Stroke(id: 's', tool: tool, color: color, width: 60, points: points);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const red = Color(0xFFDC1414);
  const blue = Color(0xFF1414DC);

  test('paper, drawing and items end up in one picture', () async {
    final askedFor = <int>[];
    final png = await renderScrapbookPng(
      scale: 0.5,
      strokes: [
        _line(blue, StrokeTool.pen, [100, 200, 980, 200]),
        _line(blue, StrokeTool.pen, [100, 900, 980, 900]),
        // Rubs out ink, not the paper.
        _line(blue, StrokeTool.eraser, [800, 100, 800, 300]),
      ],
      items: [_photo(const Offset(540, 900))],
      loadImage: (path, maxSide) {
        askedFor.add(maxSide);
        return decodeImage(solidJpeg(40, 40, red));
      },
    );

    final picture = img.decodePng(png)!;
    expect((picture.width, picture.height), (540, 720));
    (int, int, int) at(double x, double y) {
      final p = picture.getPixel(x ~/ 2, y ~/ 2);
      return (p.r.toInt(), p.g.toInt(), p.b.toInt());
    }

    expect(at(20, 20), (255, 255, 255), reason: 'paper');
    expect(at(540, 200), (0x14, 0x14, 0xDC), reason: 'ink');
    expect(at(800, 200), (255, 255, 255), reason: 'erased');
    final (r, _, b) = at(540, 900);
    expect(r > 200 && b < 60, isTrue, reason: 'the photo is over the ink');
    expect(askedFor, [240], reason: 'no larger than it shows');
  });

  test('a photo that is gone leaves an empty frame', () async {
    final png = await renderScrapbookPng(
      scale: 0.25,
      strokes: const [],
      items: [_photo(const Offset(540, 700))],
      loadImage: (_, _) async => null,
    );
    expect(img.decodePng(png), isNotNull);
  });

  test('a photo that cannot be loaded stops the export', () async {
    await expectLater(
      renderScrapbookPng(
        scale: 0.25,
        strokes: const [],
        items: [_photo(const Offset(540, 700))],
        loadImage: (_, _) async => throw StateError('offline'),
      ),
      throwsStateError,
    );
  });

  test('items are hit where they are drawn, turned ones too', () {
    final painting = ItemPainting();
    const content = ImageContent(path: 'x', width: 400, height: 100);
    expect(painting.sizeOf(content).width, kImageBaseSide + 24);
    final upright = ItemTransform(center: const Offset(500, 500));
    final turned = ItemTransform(
      center: const Offset(500, 500),
      rotation: 3.14159 / 2,
    );
    const right = Offset(700, 500);
    const below = Offset(500, 700);
    expect(painting.hits(content, upright, right), isTrue);
    expect(painting.hits(content, upright, below), isFalse);
    expect(painting.hits(content, turned, right), isFalse);
    expect(painting.hits(content, turned, below), isTrue);
    expect(painting.hits(content, upright, const Offset(500, 580)), isFalse);
    expect(
      painting.hits(content, upright, const Offset(500, 580), slop: 30),
      isTrue,
    );
    painting.clear();
  });

  test('a note reads in the direction of its own language', () {
    expect(noteDirection('مرحبا hi'), TextDirection.rtl);
    expect(noteDirection('hello'), TextDirection.ltr);
  });
}
