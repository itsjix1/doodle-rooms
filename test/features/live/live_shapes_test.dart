import 'dart:convert';

import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/live_rooms.dart';

/// Shapes in a room: one's own business until the finger lifts.
void main() {
  /// The messages about strokes from now on, as they are sent.
  List<(String, String)> listen(LiveRooms rooms) {
    final sent = <(String, String)>[];
    rooms.server.network = FakeNetwork(1)
      ..drops = (_, event, message) {
        if (event.startsWith('stroke')) sent.add((event, jsonEncode(message)));
        return false;
      };
    return sent;
  }

  test('a shape is sent whole when the finger lifts, and not before', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      final sent = listen(rooms);
      for (final shape in CanvasShape.values) {
        sara.canvas.setShape(shape);
        final known = laila.of(sara).length;
        sara.draw(points: 90, lift: false);
        final id = sara.canvas.activeStroke!.id;
        rooms.wait(2);
        expect(laila.canvas.remoteActive, isEmpty);
        // There may be reminders of the ones before.
        expect(sent.where((m) => m.$2.contains(id)), isEmpty);
        expect(sent.map((m) => m.$1).toSet(), {
          if (known > 0) LiveEvent.strokesAdd,
        });

        sent.clear();
        sara.canvas.strokeEnd();
        rooms.wait(0.5);
        expect(sent.single.$1, LiveEvent.strokesAdd);
        expect(sent.single.$2, contains(id));
        expect(laila.of(sara), hasLength(known + 1));
        expect(laila.of(sara), sara.mine);
        expect(laila.of(sara).last.shape, isTrue);
        expect(laila.of(sara).last.paintOrder, sara.mine.last.paintOrder);
      }
    });
  });

  test('one that is dropped is never heard of', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      final sent = listen(rooms);
      sara.canvas.setShape(CanvasShape.square);
      sara.draw(points: 90, lift: false);
      sara.canvas.strokeCancel();
      sara.draw(points: 1);
      rooms.wait(3);
      expect(sent, isEmpty);
      expect(laila.of(sara), isEmpty);
    });
  });

  test('right after a line by hand, both arrive', () {
    for (final pause in [0.0, 0.01, 0.1, 1.0]) {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw();
        rooms.wait(pause);
        sara.canvas.setShape(CanvasShape.circle);
        sara.draw();
        rooms.wait(pause);
        sara.canvas.setShape(null);
        sara.draw();
        rooms.wait(3);
        expect(laila.of(sara), sara.mine, reason: '$pause');
        expect([for (final s in laila.of(sara)) s.shape], [false, true, false]);
        expect(laila.livePoints, isEmpty);
      });
    }
  });

  test('a lost shape is repaired like any other stroke', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      sara.canvas.setShape(CanvasShape.bubble);
      rooms.server.network = FakeNetwork(3, loss: 0.5);
      for (var i = 0; i < 12; i++) {
        sara.draw(points: 30, from: Offset(60.0 + i * 5, 60.0 + i * 20));
        rooms.wait(0.3);
      }
      rooms.wait(15);
      expect(sara.mine, hasLength(12));
      expect(laila.of(sara), sara.mine);
    });
  });

  test('undo and redo reach the others, and so does saving', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      sara.canvas.setShape(CanvasShape.hexagon);
      sara.draw();
      rooms.wait(1);
      sara.canvas.undo();
      rooms.wait(1);
      expect(laila.of(sara), isEmpty);
      sara.canvas.redo();
      rooms.wait(1);
      expect(laila.of(sara), sara.mine);
      sara.canvasSession.save();
      rooms.wait(3);
      expect(sara.mine, isEmpty);
      for (final room in [sara, laila]) {
        expect(room.painted.single.isSaved, isTrue);
        expect(room.painted.single.shape, isTrue);
      }
      expect(rooms.strokes.saved(kLiveBoard).single.shape, isTrue);
    });
  });

  test('someone on 1.3.1 sees a line through the same points', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final omar = rooms.join(2, is131: true);
      sara.canvas.setShape(CanvasShape.rectangle);
      sara.draw();
      rooms.wait(2);
      final Stroke there = omar.of(sara).single;
      expect(there.points, sara.mine.single.points);
      expect(there.tool, StrokeTool.pen);
    });
  });
}
