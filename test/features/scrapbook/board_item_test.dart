import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:flutter_test/flutter_test.dart';

const _id = '00000000-0000-4000-8000-000000000001';

final _note = BoardItem(
  id: _id,
  authorId: 'user-1',
  content: const NoteContent(
    text: 'يوم جميل',
    color: Color(0xFF2F7A68),
    size: NoteSize.large,
    paper: false,
  ),
  transform: ItemTransform(
    center: const Offset(100.26, 200),
    scale: 1.2345,
    rotation: 0.5,
  ),
  z: -3,
  version: 7,
);

final _photo = BoardItem(
  id: _id,
  authorId: null,
  content: const ImageContent(path: 'b1/$_id.jpg', width: 1600, height: 900),
  transform: ItemTransform(center: const Offset(1, 2)),
  z: 1,
  version: 1,
);

void main() {
  group('BoardItem', () {
    test('survives the way through JSON', () {
      for (final item in [_note, _photo]) {
        final copy = BoardItem.tryParse(
          jsonDecode(jsonEncode(item.toLiveJson())),
        )!;
        expect(copy.toLiveJson(), item.toLiveJson());
        expect(copy.content, item.content);
        expect(copy.transform, item.transform);
      }
    });

    test('the server gets neither the author nor the layer', () {
      expect(_note.toRpcJson().keys, isNot(contains('author_id')));
      expect(_note.toRpcJson().keys, isNot(contains('z')));
    });

    test('refuses malformed items', () {
      Map<String, dynamic> json(BoardItem item) =>
          jsonDecode(jsonEncode(item.toLiveJson())) as Map<String, dynamic>;
      void refuses(BoardItem item, void Function(Map<String, dynamic>) spoil) {
        final bad = json(item);
        spoil(bad);
        expect(BoardItem.tryParse(bad), isNull, reason: '$bad');
      }

      expect(BoardItem.tryParse(null), isNull);
      expect(BoardItem.tryParse('x'), isNull);
      refuses(_note, (j) => j['id'] = 'nope');
      refuses(_note, (j) => j['author_id'] = 5);
      refuses(_note, (j) => j['kind'] = 'video');
      refuses(_note, (j) => j['x'] = -1);
      refuses(_note, (j) => j['y'] = 1e9);
      refuses(_note, (j) => j['x'] = '10');
      refuses(_note, (j) => j['scale'] = 0);
      refuses(_note, (j) => j['rotation'] = 4);
      refuses(_note, (j) => j['z'] = 1.5);
      refuses(_note, (j) => j['version'] = 0);
      refuses(_note, (j) => j['payload'] = null);
      refuses(_note, (j) => (j['payload'] as Map)['text'] = '  ');
      refuses(_note, (j) => (j['payload'] as Map)['text'] = 'a' * 201);
      refuses(_note, (j) => (j['payload'] as Map)['color'] = 'red');
      refuses(_note, (j) => (j['payload'] as Map)['size'] = 'huge');
      refuses(_photo, (j) => (j['payload'] as Map)['path'] = 'b1/other.jpg');
      refuses(_photo, (j) => (j['payload'] as Map)['path'] = '../$_id.jpg/x');
      refuses(_photo, (j) => (j['payload'] as Map)['path'] = 'b1/$_id.png');
      refuses(_photo, (j) => (j['payload'] as Map)['width'] = 5000);
      refuses(_photo, (j) => (j['payload'] as Map)['height'] = 0);
    });
  });

  group('ItemTransform', () {
    test('stays on the canvas and in range', () {
      final t = ItemTransform(
        center: const Offset(-50, 9999),
        scale: 100,
        rotation: 3 * math.pi,
      );
      expect(t.center, const Offset(0, 1440));
      expect(t.scale, ItemTransform.maxScale);
      expect(t.rotation.abs(), lessThanOrEqualTo(3.1416));
    });

    test('one finger moves', () {
      final t = ItemTransform(center: const Offset(100, 100)).gesture(
        startFocal: const Offset(120, 120),
        focal: const Offset(150, 110),
      );
      expect(t.center, const Offset(130, 90));
      expect(t.scale, 1);
    });

    test('two fingers scale and turn around the point between them', () {
      final t = ItemTransform(center: const Offset(200, 100)).gesture(
        startFocal: const Offset(100, 100),
        focal: const Offset(100, 100),
        scaleBy: 2,
        rotateBy: math.pi / 2,
      );
      expect(t.center, const Offset(100, 300));
      expect(t.scale, 2);
      expect(t.rotation, closeTo(math.pi / 2, 1e-4));
    });

    test('at the size limit the item does not run away', () {
      final t = ItemTransform(center: const Offset(200, 100), scale: 4).gesture(
        startFocal: const Offset(100, 100),
        focal: const Offset(100, 100),
        scaleBy: 3,
      );
      expect(t.scale, 4);
      expect(t.center, const Offset(200, 100));
    });
  });

  test('note text is stored clean and counted like on the server', () {
    expect(normalizeNoteText('  a\r\nb\u0007\tc '), 'a\nb c');
    expect(noteLength('👋🏽'), 2);
    expect(noteLength('سلام'), 4);
  });
}
