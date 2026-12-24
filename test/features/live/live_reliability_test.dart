import 'dart:ui';

import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/live_rooms.dart';

/// Live drawing over a connection that loses, delays, repeats and reorders
/// messages, through the app's own channel. Nothing is saved in these tests:
/// whatever is on the other device came over the live channel.
void main() {
  /// Loses the messages of [event] with these numbers, counted from 0.
  FakeNetwork losing(String event, Set<int> numbers) {
    var seen = -1;
    return FakeNetwork(1)
      ..drops = (_, name, _) => name == event && numbers.contains(++seen);
  }

  group('one lost message', () {
    test('of points: the stroke goes on growing, and is there in the end', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        rooms.server.network = losing(LiveEvent.strokePoints, {2});
        sara.draw(points: 80, lift: false);
        rooms.wait(0.5);
        final before = laila.livePoints.single;
        sara.move(60, start: 80);
        rooms.wait(0.5);
        expect(laila.livePoints.single, greaterThan(before + 40));

        sara.canvas.strokeEnd();
        rooms.wait(1);
        expect(laila.livePoints, isEmpty);
        expect(laila.of(sara), sara.mine);
      });
    });

    for (final event in [
      LiveEvent.strokeBegin,
      LiveEvent.strokePoints,
      LiveEvent.strokeEnd,
    ]) {
      test('of $event: the finished stroke still arrives', () {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final laila = rooms.join(2);
          rooms.server.network = losing(event, {0});
          sara.draw(points: 90);
          rooms.wait(6);
          expect(sara.mine, hasLength(1));
          expect(laila.of(sara), sara.mine);
          expect(laila.livePoints, isEmpty);
        });
      });
    }

    test('of an undo: the stroke goes from the other device too', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw();
        rooms.wait(1);
        expect(laila.of(sara), hasLength(1));
        rooms.server.network = losing(LiveEvent.strokeRemove, {0});
        sara.canvas.undo();
        rooms.wait(6);
        expect(laila.of(sara), isEmpty);
      });
    });

    test('of an undo, then drawn again and taken back at once', () {
      for (final shape in [null, CanvasShape.circle]) {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final laila = rooms.join(2);
          sara.canvas.setShape(shape);
          sara.draw();
          // Right after a reminder, so that the next message has to wait.
          rooms.wait(1.05);
          expect(laila.of(sara), hasLength(1));
          rooms.server.network = losing(LiveEvent.strokeRemove, {0});
          // The first undo is told at once, and that gets lost. The rest is
          // over before the next message.
          sara.canvas
            ..undo()
            ..redo()
            ..undo();
          rooms.wait(6);
          expect(laila.of(sara), isEmpty, reason: '$shape');
        });
      }
    });
  });

  group('a bad connection', () {
    var asked = 0;
    var answered = 0;

    /// [members] draw for ten seconds with a fifth of the messages lost.
    /// Returns how many strokes there were.
    int storm(int seed, {int members = 2, double undoShare = 0}) {
      var strokes = 0;
      LiveRooms.run((rooms) {
        final all = [for (var i = 1; i <= members; i++) rooms.join(i)];
        rooms.server.network = FakeNetwork(
          seed,
          loss: 0.2,
          repeat: 0.1,
          minDelay: const Duration(milliseconds: 30),
          maxDelay: const Duration(milliseconds: 250),
        );
        final pens = [
          for (final (i, room) in all.indexed)
            BusyPen(
              room,
              seed * 10 + i,
              undoShare: undoShare,
              shapes: seed.isEven,
            ),
        ];
        rooms.wait(10);
        for (final pen in pens) {
          pen.stop();
        }
        rooms.wait(12);
        for (final from in all) {
          strokes += from.mine.length;
          for (final to in all) {
            if (identical(from, to)) continue;
            expect(
              to.of(from),
              from.mine,
              reason: 'seed $seed: ${from.userId} on ${to.userId}',
            );
            expect(to.livePoints, isEmpty, reason: 'seed $seed');
          }
        }
        expect(rooms.strokes.saveCalls, isEmpty);
        for (final room in all) {
          final seen = rooms.server.diagnosticsOf(room.userId);
          asked += seen.repairsAsked;
          answered += seen.repairsAnswered;
        }
      });
      return strokes;
    }

    test('every finished stroke arrives, over many runs', () {
      var strokes = 0;
      for (var seed = 1; seed <= 40; seed++) {
        strokes += storm(seed);
      }
      expect(strokes, greaterThan(500));
      expect(asked, greaterThan(50));
      expect(answered, inInclusiveRange(50, asked * 1.2));
    });

    test('also with four members drawing at once', () {
      for (var seed = 1; seed <= 12; seed++) {
        storm(seed, members: 4);
      }
    });

    test('also when some are taken back', () {
      for (var seed = 1; seed <= 15; seed++) {
        storm(seed, undoShare: 0.3);
      }
    });
  });

  group('the messages of a room', () {
    for (final (drawing, present) in [(1, 2), (2, 2), (1, 4), (2, 4), (4, 4)]) {
      test('stay under 60 a second with $drawing of $present drawing', () {
        LiveRooms.run((rooms) {
          final all = [for (var i = 1; i <= present; i++) rooms.join(i)];
          rooms.wait(3);
          final start = liveNow;
          final pens = [
            for (final room in all.take(drawing))
              BusyPen(room, 7, longStrokes: true),
          ];
          rooms.wait(20);
          final average =
              rooms.server.countedIn(start, const Duration(seconds: 20)) / 20;
          final busiest = rooms.server.busiestSecond(start);
          printOnFailure('$drawing of $present: $average, at most $busiest');
          expect(average, lessThan(60));
          expect(busiest, lessThan(75));
          for (final pen in pens) {
            pen.stop();
          }
        });
      });
    }
  });

  test('moving an item shares the same messages a second', () {
    LiveRooms.run((rooms) {
      final all = [for (var i = 1; i <= 4; i++) rooms.join(i)];
      rooms.wait(3);
      final start = liveNow;
      final pens = [
        for (final room in all.take(3)) BusyPen(room, 3, longStrokes: true),
      ];
      final id = const Uuid().v4();
      BoardItem at(double x) => BoardItem(
        id: id,
        authorId: all.last.userId,
        content: const NoteContent(text: 'x', color: Color(0xFF1E1E24)),
        transform: ItemTransform(center: Offset(x, 100)),
        z: 1,
        version: 1,
      );
      for (var i = 0; i < 600; i++) {
        all.last.live.sendItem(ItemUpsertMessage(at(i / 2), moving: true));
        rooms.wait(1 / 60);
      }
      all.last.live
        ..sendItem(ItemUpsertMessage(at(400), moving: true))
        ..sendItem(ItemUpsertMessage(at(500)));
      rooms.wait(1);
      final moves = [
        for (final r in rooms.server.relayed)
          if (r.event == LiveEvent.itemUpsert)
            (LiveEnvelope.decode(
                  r.event,
                  r.message['payload'] ?? r.message,
                )!.message
                as ItemUpsertMessage),
      ];
      expect(moves.length, inInclusiveRange(15, 60));
      // Nothing old after the place where it was let go.
      expect(moves.last.moving, isFalse);
      expect(moves.last.item.transform.center.dx, 500);
      expect(rooms.server.busiestSecond(start), lessThan(75));
      for (final pen in pens) {
        pen.stop();
      }
    });
  });

  group('leaving and coming back', () {
    test('a short look at another app does not take the drawing away', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw();
        rooms.wait(1);
        sara.live.setAway(true);
        rooms.wait(5);
        sara.live.setAway(false);
        rooms.wait(3);
        expect(laila.of(sara), sara.mine);
      });
    });

    test('too many messages: the room comes back by itself and catches up', () {
      LiveRooms.run((rooms) {
        final all = [for (var i = 1; i <= 4; i++) rooms.join(i)];
        final pens = [for (final (i, room) in all.indexed) BusyPen(room, i)];
        rooms.wait(4);
        rooms.server
          ..messageLimit = 100
          ..cutOff();
        rooms.wait(10);
        for (final pen in pens) {
          pen.stop();
        }
        rooms.wait(15);
        expect(rooms.server.cutOffs, 1, reason: 'not again');
        for (final room in all) {
          final seen = rooms.server.diagnosticsOf(room.userId);
          expect(seen.rejoins, hasLength(1));
          expect(seen.rejoins.single.reason, contains('Too many messages'));
          expect(seen.sentRate.most, greaterThan(0));
          expect(seen.receivedRate.most, greaterThan(0));
        }
        for (final from in all) {
          expect(from.live.status, LiveStatus.connected);
          for (final to in all) {
            if (!identical(from, to)) expect(to.of(from), from.mine);
          }
        }
      });
    });
  });

  test('strokes keep the order of their author', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      var ends = 0;
      rooms.server.network = FakeNetwork(1)
        // Everything about the second stroke, until it is asked for.
        ..drops = (from, event, message) {
          if (from != sara.userId || sara.mine.length != 1) {
            return event == LiveEvent.strokeEnd && ++ends == 2;
          }
          return true;
        };
      sara.canvas.setTool(StrokeTool.pen);
      for (var i = 0; i < 4; i++) {
        sara.draw(from: Offset(60, 60.0 + i * 80));
        rooms.wait(0.4);
      }
      rooms.wait(8);
      expect(laila.of(sara), sara.mine);
      expect(laila.of(sara), hasLength(4));
    });
  });
}
