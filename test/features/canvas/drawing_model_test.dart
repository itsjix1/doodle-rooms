import 'dart:convert';
import 'dart:ui';

import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_gestures.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/save_batches.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_points.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke _s(
  String id, {
  int? seq,
  int? order,
  List<double> points = const [1, 2, 3, 4],
}) => Stroke(
  id: id,
  tool: StrokeTool.pen,
  color: const Color(0xFF1E1E24),
  width: 6,
  points: points,
  seq: seq,
  paintOrder: order,
);

List<String> _ids(List<Stroke> strokes) => [for (final s in strokes) s.id];

void main() {
  group('Stroke', () {
    test('round-trips through JSON as save_strokes expects it', () {
      final stroke = Stroke(
        id: '0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3f1',
        tool: StrokeTool.marker,
        color: const Color(0xFFF07C9B),
        width: 24,
        points: const [10, 20.5, 30.1, 40],
      );
      final json = stroke.toJson();
      expect(json, {
        'id': '0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3f1',
        'tool': 'marker',
        'color': '#F07C9B',
        'width': 24.0,
        'points': [10.0, 20.5, 30.1, 40.0],
      });
      expect(Stroke.fromJson(jsonDecode(jsonEncode(json))), stroke);
    });

    test('the eraser sends no colour', () {
      final eraser = Stroke(
        id: 'e',
        tool: StrokeTool.eraser,
        color: const Color(0xFFFF0000),
        width: 30,
        points: const [1, 1],
      );
      expect(eraser.toJson().containsKey('color'), isFalse);
      expect(Stroke.fromJson(eraser.toJson()), eraser);
    });

    test('reads server rows with seq and lower-case colours', () {
      final stroke = Stroke.fromJson({
        'id': 'x',
        'seq': 42,
        'tool': 'pen',
        'color': '#1e1e24',
        'width': 6,
        'points': [1, 2],
        'author_id': null,
        'created_at': '2026-12-18T10:00:00Z',
      });
      expect(stroke.seq, 42);
      expect(stroke.color, const Color(0xFF1E1E24));
      expect(stroke.width, 6.0);
    });

    test(
      'has the paint order of the server, or before there was one the seq',
      () {
        final row = _s('a').toJson()..['seq'] = 42;
        expect(Stroke.fromJson({...row, 'paint_order': 7}).paintOrder, 7);
        expect(Stroke.fromJson(row).paintOrder, 42);
        expect(_s('a').toJson().containsKey('paint_order'), isFalse);
        expect(_s('a', order: 7).toJson()['paint_order'], 7);
        // Of an old draft, or a damaged one.
        for (final wrong in [null, 0, -3, 1.5, '7', true]) {
          final json = {..._s('a').toJson(), 'paint_order': wrong};
          expect(Stroke.fromJson(json).paintOrder, isNull, reason: '$wrong');
        }
      },
    );

    test('strokes are painted by paint order, then by id', () {
      final strokes = [
        _s('c', order: 2),
        _s('a', order: 9),
        _s('b', order: 2),
        _s('d', order: 1),
      ];
      expect(_ids(inPaintOrder(strokes)), ['d', 'b', 'c', 'a']);
    });

    test('ids of pieces follow each other', () {
      String after(String id, [int times = 1]) {
        for (var i = 0; i < times; i++) {
          final next = pieceIdAfter(id);
          expect(next.compareTo(id), greaterThan(0));
          id = next;
        }
        return id;
      }

      expect(
        after('0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3f1'),
        '0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3f2',
      );
      expect(
        after('0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3f1', 20),
        '0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a405',
      );
      expect(
        after('0b7c8e4e-8a51-4f69-9d1a-ffffffffffff'),
        '0b7c8e4e-8a51-4f69-9d1b-000000000000',
      );
    });

    test('colours are stored opaque, as #RRGGBB', () {
      expect(colorToHex(const Color(0x80123456)), '#123456');
      expect(colorFromHex('#a0b1c2'), const Color(0xFFA0B1C2));
      expect(() => colorFromHex('#FFF'), throwsFormatException);
    });
  });

  group('DrawingDocument', () {
    test('undo and redo work on unsaved strokes', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'));
      expect(doc.canUndo, isTrue);
      expect(doc.canRedo, isFalse);

      expect(doc.undo()?.id, 'b');
      expect(_ids(doc.unsaved), ['a']);
      expect(doc.canRedo, isTrue);

      expect(doc.redo()?.id, 'b');
      expect(_ids(doc.unsaved), ['a', 'b']);

      doc
        ..undo()
        ..undo();
      expect(doc.unsaved, isEmpty);
      expect(doc.undo(), isNull);
      expect(doc.redo()?.id, 'a');
    });

    test('a new stroke clears the redo stack', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..undo()
        ..add(_s('b'));
      expect(doc.canRedo, isFalse);
      expect(_ids(doc.unsaved), ['b']);
    });

    test('saved strokes cannot be undone', () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('old', seq: 1)])
        ..add(_s('a'))
        ..markSaved({'a': 2});
      expect(doc.canUndo, isFalse);
      expect(doc.undo(), isNull);
      expect(_ids(doc.committed), ['old', 'a']);
    });

    test('markSaved moves strokes to committed, same id, same place', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'))
        ..add(_s('c'));
      final revision = doc.paintRevision;
      doc.markSaved({'a': 10, 'b': 11});
      expect(_ids(doc.committed), ['a', 'b']);
      expect(doc.committed.map((s) => s.seq), [10, 11]);
      expect(_ids(doc.unsaved), ['c']);

      // Whatever the seq.
      doc.markSaved({'c': 5});
      expect(_ids(doc.committed), ['a', 'b', 'c']);
      expect(doc.lastSeq, 11);
      // Nothing to paint.
      expect(doc.paintRevision, revision);
    });

    test('the server has the last word on the paint order', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'))
        ..add(_s('c'));
      final revision = doc.paintRevision;
      doc.markSaved({'a': 1, 'b': 2}, paintOrders: {'a': 2000000, 'b': 2});
      expect(_ids(doc.strokes), ['b', 'c', 'a']);
      expect(doc.paintRevision, isNot(revision));
      expect(doc.add(_s('d')).paintOrder, 2000001);
    });

    test('markSaved ignores ids it does not know and repeats', () {
      final doc = DrawingDocument()..add(_s('a'));
      doc
        ..markSaved({'zzz': 1})
        ..markSaved({'a': 2})
        ..markSaved({'a': 2});
      expect(_ids(doc.committed), ['a']);
      expect(doc.unsaved, isEmpty);
    });

    test('a stroke undone while it was being saved is committed anyway', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..undo()
        ..markSaved({'a': 1});
      expect(_ids(doc.committed), ['a']);
      expect(doc.canRedo, isFalse);
    });

    test('restoreUnsaved skips strokes that are already saved or present', () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('saved', seq: 1)])
        ..add(_s('here'));
      final restored = doc.restoreUnsaved([
        _s('saved'),
        _s('here'),
        _s('new1'),
        _s('new2'),
      ]);
      expect(restored, 2);
      expect(_ids(doc.unsaved), ['here', 'new1', 'new2']);
    });

    test('loading committed strokes drops unsaved copies of them', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'))
        ..loadCommitted([_s('b', seq: 3), _s('x', seq: 1)]);
      expect(_ids(doc.committed), ['x', 'b']);
      expect(_ids(doc.unsaved), ['a']);

      // Again: what is gone from the server is gone.
      doc.loadCommitted([_s('y', seq: 2)]);
      expect(_ids(doc.committed), ['y']);
      expect(doc.committedCount, 1);
      expect(doc.lastSeq, 2);
      expect(doc.contains('x'), isFalse);
    });

    test('discardUnsaved clears unsaved strokes and redo', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'))
        ..undo()
        ..discardUnsaved();
      expect(doc.unsaved, isEmpty);
      expect(doc.canRedo, isFalse);
    });
  });

  group('the paint order', () {
    test('is one more than the highest known', () {
      final doc = DrawingDocument();
      expect(doc.add(_s('a')).paintOrder, 1);
      doc.loadCommitted([
        _s('b', seq: 9, order: 4),
        _s('c', seq: 10, order: 3),
      ]);
      expect(doc.add(_s('d')).paintOrder, 5);
      doc.addRemote(_s('e', order: 20), authorId: 'u2');
      expect(doc.add(_s('f')).paintOrder, 21);
      // Not used again.
      doc
        ..undo()
        ..removeRemoteOf('u2');
      expect(doc.add(_s('g')).paintOrder, 22);
      expect(_ids(doc.strokes), ['a', 'c', 'b', 'd', 'g']);
    });

    test('puts a late stroke under newer ones, whoever drew them', () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('saved', seq: 1, order: 3)])
        ..addRemote(_s('late', order: 2), authorId: 'u2')
        ..add(_s('mine'))
        ..addRemote(_s('same-b', order: 4), authorId: 'u3')
        ..addRemote(_s('first', order: 1), authorId: 'u3');
      expect(_ids(doc.strokes), ['first', 'late', 'saved', 'mine', 'same-b']);
      expect(_ids(doc.pending), ['first', 'late', 'mine', 'same-b']);
    });

    test('of a stroke without one is the highest on arrival, also later', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..addRemote(_s('old-1'), authorId: 'u2')
        ..add(_s('b'))
        ..addRemote(_s('old-2'), authorId: 'u2');
      expect(_ids(doc.strokes), ['a', 'old-1', 'b', 'old-2']);
      // They left, and came back.
      doc
        ..removeRemoteOf('u2')
        ..add(_s('c'))
        ..addRemote(_s('old-2'), authorId: 'u2')
        ..addRemote(_s('old-1'), authorId: 'u2');
      expect(_ids(doc.strokes), ['a', 'old-1', 'b', 'old-2', 'c']);
    });

    test('of a remote stroke changes when its author says so', () {
      final doc = DrawingDocument()
        ..addRemote(_s('x'), authorId: 'u2')
        ..add(_s('mine'));
      expect(doc.addRemote(_s('x', order: 9), authorId: 'u3'), isFalse);
      expect(doc.addRemote(_s('mine', order: 9), authorId: 'u2'), isFalse);
      expect(_ids(doc.strokes), ['x', 'mine']);
      expect(doc.addRemote(_s('x', order: 9), authorId: 'u2'), isTrue);
      expect(_ids(doc.strokes), ['mine', 'x']);
      expect(doc.remoteCount, 1);
    });

    test('out of all proportion is not believed, and nobody gets stuck', () {
      const far = DrawingDocument.maxOrderAhead;
      final doc = DrawingDocument()
        ..loadCommitted([_s('saved', seq: 1, order: 10)])
        ..addRemote(_s('wild', order: 9007199254740991), authorId: 'u2');
      expect(doc['wild']!.paintOrder, 11);
      doc.addRemote(_s('most', order: 10 + far), authorId: 'u2');
      final next = doc.add(_s('mine'));
      expect(next.paintOrder, 11 + far);
      expect(_ids(doc.strokes).last, 'mine');
      // Another device that gets it puts it in the same place, though it is
      // more than it believes.
      final other = DrawingDocument()
        ..loadCommitted([_s('saved', seq: 1, order: 10)])
        ..addRemote(_s('wild', order: 9007199254740991), authorId: 'u2')
        ..addRemote(_s('most', order: 10 + far), authorId: 'u2')
        ..addRemote(next, authorId: 'u3');
      expect(_ids(other.strokes), _ids(doc.strokes));
    });

    test('is one for all pieces of a line, and nothing gets in between', () {
      final ids = ['0b7c8e4e-8a51-4f69-9d1a-58b0c3e6a3ff'];
      while (ids.length < 4) {
        ids.add(pieceIdAfter(ids.last));
      }
      final doc = DrawingDocument();
      final line = doc.addLine([for (final id in ids) _s(id)]);
      expect({for (final s in line) s.paintOrder}, {1});
      doc
        ..addRemote(
          _s('0a000000-0000-4000-8000-000000000000', order: 1),
          authorId: 'u',
        )
        ..addRemote(
          _s('0c000000-0000-4000-8000-000000000000', order: 1),
          authorId: 'u',
        );
      expect(_ids(doc.strokes).sublist(1, 5), ids);
    });

    test('stays through undo and redo', () {
      final doc = DrawingDocument()
        ..add(_s('a'))
        ..add(_s('b'))
        ..undo()
        ..addRemote(_s('theirs', order: 3), authorId: 'u2')
        ..redo();
      expect(_ids(doc.strokes), ['a', 'b', 'theirs']);
      doc
        ..undo()
        ..undo()
        ..redo()
        ..redo();
      expect(_ids(doc.strokes), ['a', 'b', 'theirs']);
      expect(_ids(doc.unsaved), ['a', 'b']);
    });

    test('stays in a draft; one of an older app goes on top', () {
      final doc = DrawingDocument()
        ..loadCommitted([
          _s('s1', seq: 1, order: 1),
          _s('s2', seq: 2, order: 5),
        ])
        ..restoreUnsaved([_s('d1', order: 2), _s('d2', order: 6)]);
      expect(_ids(doc.strokes), ['s1', 'd1', 's2', 'd2']);
      final before = DrawingDocument()
        ..loadCommitted([
          _s('s1', seq: 1, order: 1),
          _s('s2', seq: 2, order: 5),
        ])
        ..restoreUnsaved([_s('d1'), _s('d2'), _s('d3', order: 1 << 60)]);
      expect(_ids(before.strokes), ['s1', 's2', 'd1', 'd2', 'd3']);
      expect(before.unsaved.map((s) => s.paintOrder), [6, 7, 8]);
    });

    test('a fetched stroke moves where the server has it', () {
      final doc = DrawingDocument()
        // Saved by an app that does not say where.
        ..addRemote(_s('old'), authorId: 'u2')
        ..add(_s('mine'))
        ..markSaved({'old': 1}, remoteAuthorId: 'u2');
      expect(_ids(doc.strokes), ['old', 'mine']);
      expect(doc.addCommitted([_s('old', seq: 1, order: 7)]), 1);
      expect(_ids(doc.strokes), ['mine', 'old']);
      expect(doc.addCommitted([_s('old', seq: 1, order: 7)]), 0);
      expect(doc.committedCount, 1);
    });

    test('many at once end in the same order as one by one', () {
      final all = [
        for (var i = 0; i < 200; i++)
          _s('s${i * 37 % 200}', order: 1 + i * 53 % 90),
      ];
      final atOnce = DrawingDocument()..restoreUnsaved(all);
      final oneByOne = DrawingDocument();
      for (final stroke in all) {
        oneByOne.addRemote(stroke, authorId: 'u2');
      }
      expect(_ids(atOnce.strokes), _ids(oneByOne.strokes));
      expect(_ids(atOnce.strokes), _ids(inPaintOrder(all)));
      expect(oneByOne.removeRemote([for (var i = 0; i < 50; i++) 's$i']), 50);
      expect(_ids(oneByOne.strokes), [
        for (final s in inPaintOrder(all))
          if (int.parse(s.id.substring(1)) >= 50) s.id,
      ]);
      atOnce.discardUnsaved();
      expect(atOnce.strokes, isEmpty);
    });
  });

  group('CanvasController', () {
    late CanvasController controller;
    var nextId = 0;

    setUp(() {
      controller = CanvasController(newId: () => 'id${nextId++}')
        ..setViewportSize(const Size(270, 360));
    });
    tearDown(() => controller.dispose());

    test('a gesture becomes a stroke in logical units', () {
      controller
        ..strokeStart(const Offset(10, 10))
        ..strokeUpdate(const Offset(100, 10))
        ..strokeUpdate(const Offset(200, 10))
        ..strokeEnd();
      final stroke = controller.document.unsaved.single;
      // 270 px show 1080 units: 4 units per pixel.
      expect(stroke.points.first, 40);
      expect(stroke.points[1], 40);
      expect(stroke.points[stroke.points.length - 2], 800);
      expect(stroke.tool, StrokeTool.pen);
      expect(stroke.width, kDefaultStrokeWidths[StrokeTool.pen]);
      // A straight line is simplified to its ends.
      expect(stroke.pointCount, 2);
    });

    test('a tap is a dot', () {
      controller
        ..strokeStart(const Offset(50, 50))
        ..strokeEnd();
      expect(controller.document.unsaved.single.points, [200, 200]);
    });

    test('a cancelled stroke leaves nothing', () {
      controller
        ..strokeStart(const Offset(50, 50))
        ..strokeUpdate(const Offset(60, 60))
        ..strokeCancel()
        ..strokeEnd();
      expect(controller.document.unsaved, isEmpty);
      expect(controller.activeStroke, isNull);
    });

    test('tools keep their own sizes; colours switch back from the eraser', () {
      controller
        ..setWidth(12)
        ..setTool(StrokeTool.eraser)
        ..setWidth(50);
      expect(controller.widthOf(StrokeTool.pen), 12);
      expect(controller.width, 50);
      controller.setColor(const Color(0xFFF07C9B));
      expect(controller.tool, StrokeTool.pen);
      expect(controller.color, const Color(0xFFF07C9B));
      controller.setWidth(500);
      expect(controller.width, 80);
    });

    test('undo and redo are off while saving', () {
      controller
        ..strokeStart(const Offset(50, 50))
        ..strokeEnd()
        ..historyLocked = true;
      expect(controller.canUndo, isFalse);
      controller.undo();
      expect(controller.document.unsavedCount, 1);
      controller.historyLocked = false;
      controller.undo();
      expect(controller.document.unsavedCount, 0);
    });

    test('does not draw while drawing is disabled', () {
      controller
        ..drawingEnabled = false
        ..strokeStart(const Offset(50, 50))
        ..strokeEnd();
      expect(controller.document.unsaved, isEmpty);
    });
  });

  group('CanvasGestureTracker', () {
    late _Recorder target;
    late CanvasGestureTracker tracker;

    setUp(() {
      target = _Recorder();
      tracker = CanvasGestureTracker(target);
    });

    Duration ms(int value) => Duration(milliseconds: value);

    test('one finger draws', () {
      tracker
        ..pointerDown(1, const Offset(10, 10))
        ..pointerMove(1, const Offset(20, 20))
        ..pointerUp(1);
      expect(target.events, ['start', 'update', 'end']);
    });

    test(
      'a second finger soon after turns into pan and zoom, no stray dot',
      () {
        tracker
          ..pointerDown(1, const Offset(10, 10), timestamp: ms(0))
          ..pointerMove(1, const Offset(12, 12))
          ..pointerDown(2, const Offset(110, 10), timestamp: ms(80))
          ..pointerMove(2, const Offset(140, 10))
          ..pointerUp(1)
          ..pointerUp(2);
        expect(target.events, [
          'start',
          'update',
          'cancel',
          'transformStart',
          'transformUpdate',
          'transformEnd',
        ]);
      },
    );

    test('after pan and zoom the last finger does not draw', () {
      tracker
        ..pointerDown(1, const Offset(10, 10), timestamp: ms(0))
        ..pointerDown(2, const Offset(110, 10), timestamp: ms(20))
        ..pointerUp(2)
        ..pointerMove(1, const Offset(60, 60))
        ..pointerUp(1);
      expect(target.events.where((e) => e == 'update' || e == 'end'), isEmpty);

      // Everything lifted: the next touch draws again.
      tracker
        ..pointerDown(3, const Offset(10, 10), timestamp: ms(900))
        ..pointerUp(3);
      expect(target.events.skip(target.events.length - 2), ['start', 'end']);
    });

    test('a palm landing during a stroke is ignored', () {
      tracker
        ..pointerDown(1, const Offset(10, 10), timestamp: ms(0))
        ..pointerMove(1, const Offset(80, 10))
        ..pointerDown(2, const Offset(200, 300), timestamp: ms(600))
        ..pointerMove(2, const Offset(210, 300))
        ..pointerMove(1, const Offset(90, 10))
        ..pointerUp(2)
        ..pointerUp(1);
      expect(target.events, ['start', 'update', 'update', 'end']);
    });

    test('a touch with a palm-sized contact is ignored', () {
      tracker
        ..pointerDown(1, const Offset(10, 10), radius: 60)
        ..pointerMove(1, const Offset(30, 30))
        ..pointerUp(1)
        ..pointerDown(2, const Offset(10, 10), radius: 60)
        ..pointerDown(3, const Offset(50, 50), radius: 8)
        ..pointerUp(3);
      expect(target.events, ['start', 'end']);
    });

    test('a cancelled touch cancels the stroke', () {
      tracker
        ..pointerDown(1, const Offset(10, 10))
        ..pointerMove(1, const Offset(30, 30))
        ..pointerCancel(1);
      expect(target.events, ['start', 'update', 'cancel']);
    });
  });

  group('buildSaveBatches', () {
    List<Stroke> many(int count, {int points = 2}) => [
      for (var i = 0; i < count; i++)
        _s('s$i', points: [for (var j = 0; j < points * 2; j++) 1000.5]),
    ];

    test('splits by stroke count, keeping order', () {
      final strokes = many(650);
      final batches = buildSaveBatches(strokes);
      expect(batches.map((b) => b.length), [300, 300, 50]);
      expect(batches.expand((b) => b).toList(), strokes);
    });

    test('splits by size', () {
      // About 28 KB each: 18 fit in 512 KiB.
      final strokes = many(40, points: 2000);
      final batches = buildSaveBatches(strokes);
      for (final batch in batches) {
        final bytes = utf8
            .encode(jsonEncode([for (final s in batch) s.toJson()]))
            .length;
        expect(bytes, lessThanOrEqualTo(kMaxSaveBytes));
      }
      expect(batches.length, greaterThan(1));
      expect(batches.expand((b) => b).toList(), strokes);
    });

    test('nothing to save, nothing to send', () {
      expect(buildSaveBatches(const []), isEmpty);
    });
  });

  group('DrawingDocument with other members\' strokes', () {
    test('pending strokes keep the order they arrived in', () {
      final doc = DrawingDocument()
        ..add(_s('mine-1'))
        ..addRemote(_s('theirs-1'), authorId: 'u2')
        ..add(_s('mine-2'))
        ..addRemote(_s('theirs-2'), authorId: 'u3');
      expect(_ids(doc.pending), ['mine-1', 'theirs-1', 'mine-2', 'theirs-2']);
      expect(_ids(doc.unsaved), ['mine-1', 'mine-2']);
      expect(_ids(doc.remote), ['theirs-1', 'theirs-2']);

      // A redone stroke goes back to where it was.
      doc
        ..undo()
        ..undo()
        ..redo();
      expect(_ids(doc.pending), ['mine-1', 'theirs-1', 'theirs-2']);
    });

    test('every change bumps the paint revision, but not saving', () {
      final doc = DrawingDocument();
      final revisions = <int>{doc.paintRevision};
      doc.addRemote(_s('a'), authorId: 'u2');
      revisions.add(doc.paintRevision);
      doc.add(_s('b'));
      revisions.add(doc.paintRevision);
      doc.removeRemote(['a']);
      revisions.add(doc.paintRevision);
      doc.markSaved({'b': 1});
      revisions.add(doc.paintRevision);
      expect(revisions, hasLength(4));
    });

    test('a stroke id is only ever in one place', () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('saved', seq: 1)])
        ..add(_s('mine'));
      expect(doc.addRemote(_s('saved'), authorId: 'u2'), isFalse);
      expect(doc.addRemote(_s('mine'), authorId: 'u2'), isFalse);
      expect(doc.addRemote(_s('new'), authorId: 'u2'), isTrue);
      expect(doc.addRemote(_s('new'), authorId: 'u2'), isFalse);
      expect(doc.remoteCount, 1);
    });

    test('remote strokes are removed by their author only', () {
      final doc = DrawingDocument()
        ..addRemote(_s('a'), authorId: 'u2')
        ..addRemote(_s('b'), authorId: 'u2')
        ..addRemote(_s('c'), authorId: 'u3');
      expect(doc.removeRemote(['a', 'c'], authorId: 'u3'), 1);
      expect(_ids(doc.remote), ['a', 'b']);
      expect(doc.removeRemoteOf('u2'), 2);
      expect(doc.remote, isEmpty);
    });

    test("a member's save moves only their remote strokes", () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('old', seq: 5)])
        ..add(_s('mine'))
        ..addRemote(_s('theirs'), authorId: 'u2')
        ..addRemote(_s('other'), authorId: 'u3');
      final revision = doc.paintRevision;

      final moved = doc.markSaved({
        'theirs': 3,
        'mine': 4,
        'other': 6,
      }, remoteAuthorId: 'u2');
      expect(moved, {'theirs'});
      expect(_ids(doc.committed), ['old', 'theirs']);
      expect(doc.committed.last.seq, 3);
      expect(_ids(doc.strokes), ['old', 'mine', 'theirs', 'other']);
      expect(doc.paintRevision, revision);
      expect(_ids(doc.unsaved), ['mine']);
      expect(_ids(doc.remote), ['other']);
    });

    test('addCommitted merges fetched strokes without duplicates', () {
      final doc = DrawingDocument()
        ..loadCommitted([_s('a', seq: 1), _s('c', seq: 3)])
        ..add(_s('mine'))
        ..addRemote(_s('theirs'), authorId: 'u2');

      expect(doc.addCommitted([_s('d', seq: 4), _s('c', seq: 3)]), 1);

      // In the middle, with pending copies of strokes now saved.
      expect(
        doc.addCommitted([
          _s('b', seq: 2),
          _s('mine', seq: 5),
          _s('theirs', seq: 6),
          _s('b', seq: 2),
        ]),
        3,
      );
      expect(_ids(doc.committed), ['a', 'b', 'c', 'd', 'mine', 'theirs']);
      expect(doc.pending, isEmpty);
      expect(doc.lastSeq, 6);
      expect(doc.addCommitted([_s('a', seq: 1)]), 0);
    });

    test('loading the committed strokes drops saved remote copies', () {
      final doc = DrawingDocument()
        ..addRemote(_s('x'), authorId: 'u2')
        ..addRemote(_s('y'), authorId: 'u2')
        ..loadCommitted([_s('x', seq: 1)]);
      expect(_ids(doc.remote), ['y']);
      expect(doc.remoteAuthorOf('x'), isNull);
    });
  });

  group('CanvasController live strokes', () {
    test('a stroke keeps the id it started with, and points are rounded', () {
      final controller = CanvasController()
        ..setViewportSize(const Size(270, 360))
        ..strokeStart(const Offset(10.03, 10.07));
      final id = controller.activeStroke!.id;
      controller.strokeUpdate(const Offset(40.11, 30.29));
      for (final v in controller.activeStroke!.points) {
        expect((v * 10).roundToDouble(), closeTo(v * 10, 1e-9));
      }
      controller.strokeEnd();
      expect(controller.document.unsaved.single.id, id);
      controller.dispose();
    });

    test('the receiving side prepares the same strokes from the points', () {
      final controller = CanvasController()
        ..setViewportSize(const Size(270, 360))
        ..strokeStart(const Offset(10, 10));
      // A long wiggly line, split into pieces when saved.
      for (var i = 1; i < 3000; i++) {
        controller.strokeUpdate(Offset(10 + i * 0.08, i.isEven ? 100 : 120));
      }
      final listener = _EndListener();
      controller
        ..strokeListener = listener
        ..strokeEnd();
      final points = listener.ended!.points;
      final pieces = controller.document.unsaved;
      expect(pieces.length, greaterThan(1));
      expect({for (final piece in pieces) piece.paintOrder}, {1});
      expect(_ids(controller.document.strokes), _ids(pieces));

      var next = 1;
      final remote = strokesFromPoints(
        id: pieces.first.id,
        tool: StrokeTool.pen,
        color: kDefaultInkColor,
        width: controller.width,
        points: points,
        newId: () => pieces[next++].id,
      );
      expect([for (final s in remote) s.withPaintOrder(1)], pieces);
      controller.dispose();
    });
  });
}

class _Recorder implements CanvasGestureTarget {
  final List<String> events = [];

  @override
  void strokeStart(Offset position) => events.add('start');
  @override
  void strokeUpdate(Offset position) => events.add('update');
  @override
  void strokeEnd() => events.add('end');
  @override
  void strokeCancel() => events.add('cancel');
  @override
  void transformStart(Offset focal, double span) =>
      events.add('transformStart');
  @override
  void transformUpdate(Offset focal, double span) =>
      events.add('transformUpdate');
  @override
  void transformEnd() => events.add('transformEnd');
  @override
  bool secondFingerCancels = false;
}

class _EndListener implements LocalStrokeListener {
  ActiveStroke? ended;

  @override
  void localStrokeStarted(ActiveStroke stroke) {}
  @override
  void localStrokePointsAdded(ActiveStroke stroke) {}
  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) =>
      ended = stroke;
  @override
  void localStrokeCancelled(String id) {}
}
