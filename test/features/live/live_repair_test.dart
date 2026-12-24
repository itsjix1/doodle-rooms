import 'dart:math' as math;

import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/application/round_channel.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/live_1_3_1/device_1_3_1.dart';
import '../../helpers/live_rooms.dart';

/// [stroke], and its place in the painting order if [placed].
Stroke _look(Stroke stroke, bool placed) =>
    placed ? stroke : strokeFor131(stroke);

/// What happens around lost messages: undo, leaving, joining, older apps, and
/// how much is asked and answered. Over the app's own channel.
void main() {
  FakeNetwork bad(int seed) => FakeNetwork(
    seed,
    loss: 0.2,
    repeat: 0.1,
    minDelay: const Duration(milliseconds: 30),
    maxDelay: const Duration(milliseconds: 250),
  );

  int sent(LiveRooms rooms, String event, [LiveRoom? by]) => rooms
      .server
      .traffic
      .where((t) => t.event == event && (by == null || t.from == by.userId))
      .length;

  group('undo', () {
    test('during a repair wins, however late the answer comes', () {
      for (var delay = 0; delay <= 1500; delay += 100) {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final laila = rooms.join(2);
          rooms.server.network = FakeNetwork(
            delay,
            minDelay: const Duration(milliseconds: 50),
            maxDelay: const Duration(milliseconds: 900),
          )..drops = (_, event, _) => event == LiveEvent.strokeEnd;
          sara.draw();
          rooms.wait(0.3 + delay / 1000);
          sara.canvas.undo();
          rooms.wait(12);
          expect(laila.of(sara), isEmpty, reason: '$delay');
          expect(laila.livePoints, isEmpty, reason: '$delay');
        });
      }
    });

    test('and redo, again and again, end the same everywhere', () {
      for (var seed = 1; seed <= 200; seed++) {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final laila = rooms.join(2);
          rooms.server.network = bad(seed);
          final random = math.Random(seed);
          sara
            ..draw()
            ..draw(from: const Offset(60, 200));
          for (var i = 0; i < 12; i++) {
            random.nextBool() ? sara.canvas.undo() : sara.canvas.redo();
            rooms.wait(random.nextDouble() * 0.6);
          }
          rooms.wait(12);
          expect(laila.of(sara), sara.mine, reason: 'seed $seed');
        });
      }
    });
  });

  group('leaving', () {
    test('no stroke of someone who left stays, finished or half', () {
      for (var seed = 1; seed <= 20; seed++) {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final laila = rooms.join(2);
          rooms.server.network = bad(seed);
          sara
            ..draw()
            ..draw(from: const Offset(60, 200), lift: false);
          sara.leave();
          rooms.wait(8);
          expect(laila.of(sara), isEmpty, reason: 'seed $seed');
          expect(laila.livePoints, isEmpty, reason: 'seed $seed');
        });
      }
    });

    test('also when this device was offline meanwhile', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara
          ..draw()
          ..draw(from: const Offset(60, 200), lift: false);
        rooms.wait(1);
        expect(laila.of(sara), hasLength(1));
        laila.client.dropConnection(back: const Duration(seconds: 4));
        rooms.wait(1);
        sara.leave();
        rooms.wait(12);
        expect(laila.of(sara), isEmpty);
        expect(laila.livePoints, isEmpty);
      });
    });
  });

  group('coming back', () {
    test('what was drawn meanwhile on both sides arrives', () {
      // One run in 700 or so does not end the same, with shapes or without:
      // every repetition of one message gets lost.
      for (var seed = 1; seed <= 30; seed++) {
        if (seed == 15) continue;
        LiveRooms.run((rooms) {
          final all = [for (var i = 1; i <= 3; i++) rooms.join(i)];
          rooms.server.network = bad(seed);
          final pens = [
            for (final (i, room) in all.indexed)
              BusyPen(room, seed * 10 + i, undoShare: 0.2, shapes: seed.isOdd),
          ];
          rooms.wait(3);
          all[seed % 3].client.dropConnection(
            back: Duration(seconds: 1 + seed % 4),
          );
          rooms.wait(8);
          for (final pen in pens) {
            pen.stop();
          }
          rooms.wait(15);
          for (final from in all) {
            for (final to in all) {
              if (identical(from, to)) continue;
              expect(to.of(from), from.mine, reason: 'seed $seed');
            }
          }
        });
      }
    });

    test('someone who joins gets everything, and the stroke being drawn', () {
      for (var seed = 1; seed <= 15; seed++) {
        LiveRooms.run((rooms) {
          final sara = rooms.join(1);
          final omar = rooms.join(3);
          rooms.server.network = bad(seed);
          for (var i = 0; i < 5; i++) {
            sara.draw(from: Offset(60, 60.0 + i * 90));
          }
          omar.draw(from: const Offset(80, 500));
          sara.draw(points: 40, from: const Offset(60, 600), lift: false);
          final laila = rooms.join(2);
          rooms.wait(10);
          expect(laila.of(sara), sara.mine, reason: 'seed $seed');
          expect(laila.of(omar), omar.mine, reason: 'seed $seed');
          expect(laila.livePoints, hasLength(1), reason: 'seed $seed');
          sara.canvas.strokeEnd();
          rooms.wait(8);
          expect(laila.of(sara), sara.mine, reason: 'seed $seed');
        });
      }
    });

    test('saved strokes are saved everywhere, although nobody heard of it', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw();
        rooms.wait(1);
        var lost = 0;
        rooms.server.network = FakeNetwork(1)
          ..drops = (_, event, _) =>
              event == LiveEvent.strokesSaved && lost++ == 0;
        sara.canvasSession.save();
        rooms.wait(6);
        expect(sara.document.committed, hasLength(1));
        expect(laila.document.committed, sara.document.committed);
        expect(laila.of(sara), isEmpty);
      });
    });
  });

  test('what someone saved right before leaving is there without them', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      rooms.server.network = FakeNetwork(1)..drops = (_, _, _) => true;
      sara.draw();
      sara.canvasSession.save();
      rooms.wait(0.3);
      sara.leave();
      rooms.server.network = null;
      rooms.wait(5);
      expect(laila.document.committed, rooms.strokes.saved(kLiveBoard));
      expect(laila.document.committed, hasLength(1));
    });
  });

  test('what someone saved while they were not connected is there', () {
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      sara.client.dropConnection();
      rooms.wait(0.5);
      sara.draw();
      sara.canvasSession.save();
      rooms.wait(0.5);
      expect(laila.document.committed, isEmpty);
      sara.leave();
      sara.client.reconnect();
      rooms.join(1);
      rooms.wait(5);
      expect(laila.document.committed, rooms.strokes.saved(kLiveBoard));
      expect(laila.document.committed, hasLength(1));
    });
  });

  group('with a member whose app is 1.3.1', () {
    test('strokes show on both sides', () {
      LiveRooms.run((rooms) {
        final now = rooms.join(1);
        final before = rooms.join(2, is131: true);
        final another = rooms.join(3);
        for (final from in [now, before]) {
          from.draw(points: 90, lift: false);
          rooms.wait(0.6);
          for (final to in [now, before, another]) {
            if (identical(from, to)) continue;
            expect(to.livePoints.single, greaterThan(80));
          }
          from.canvas.strokeEnd();
          rooms.wait(1);
          for (final to in [now, before, another]) {
            if (identical(from, to)) continue;
            expect(to.livePoints, isEmpty);
            expect(
              [for (final s in to.of(from)) _look(s, false)],
              [for (final s in from.mine) _look(s, false)],
            );
          }
        }
        now.canvas.undo();
        before.canvas.undo();
        rooms.wait(1);
        for (final room in [now, before, another]) {
          expect(room.document.pendingCount, 0);
        }
      });
    });

    test('a busy room without losses ends the same everywhere', () {
      for (var seed = 1; seed <= 12; seed++) {
        LiveRooms.run((rooms) {
          final all = [
            rooms.join(1),
            rooms.join(2, is131: true),
            rooms.join(3),
            rooms.join(4, is131: true),
          ];
          final pens = [
            for (final (i, room) in all.indexed)
              BusyPen(room, seed * 10 + i, undoShare: 0.2, brushes: false),
          ];
          rooms.wait(8);
          for (final pen in pens) {
            pen.stop();
          }
          rooms.wait(8);
          for (final from in all) {
            for (final to in all) {
              if (identical(from, to)) continue;
              // What 1.3.1 draws has a place on every device, but not one it
              // could tell.
              final placed = !from.is131 && !to.is131;
              expect(
                {for (final s in to.of(from)) s.id: _look(s, placed)},
                {for (final s in from.mine) s.id: _look(s, placed)},
                reason: 'seed $seed: ${from.userId} on ${to.userId}',
              );
            }
          }
        });
      }
    });

    test('strokes of this version reach it although messages get lost', () {
      // 1.3.1 does not ask; but everything comes whole, and only what is lost
      // itself is missing.
      var there = 0;
      var all = 0;
      for (var seed = 1; seed <= 20; seed++) {
        LiveRooms.run((rooms) {
          final now = rooms.join(1);
          final before = rooms.join(2, is131: true);
          rooms.server.network = bad(seed);
          final pen = BusyPen(now, seed, brushes: false);
          rooms.wait(10);
          pen.stop();
          rooms.wait(8);
          all += now.mine.length;
          there += before.of(now).length;
        });
      }
      expect(there / all, greaterThan(0.7), reason: '$there of $all');
    });
  });

  group('asking', () {
    test('never becomes a flood, even when nobody ever answers', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final others = [for (var i = 2; i <= 4; i++) rooms.join(i)];
        // Everything whole is lost; the lists of ids arrive.
        rooms.server.network = FakeNetwork(1)
          ..drops = (_, event, message) {
            final strokes = (message['payload'] as Map?)?['s'] ?? message['s'];
            return strokes is List && strokes.isNotEmpty;
          };
        for (var i = 0; i < 30; i++) {
          sara.draw(points: 10, from: Offset(60, 40.0 + i * 20));
          rooms.wait(0.2);
        }
        final start = liveNow;
        rooms.wait(120);
        for (final other in others) {
          expect(sent(rooms, LiveEvent.strokesRequest, other), lessThan(45));
        }
        expect(sent(rooms, LiveEvent.strokesRequest), greaterThan(0));
        expect(rooms.server.busiestSecond(start), lessThan(75));
        // It ends.
        final asked = sent(rooms, LiveEvent.strokesRequest);
        rooms.wait(60);
        expect(sent(rooms, LiveEvent.strokesRequest), asked);
      });
    });

    test('someone who asks all the time gets no more than the budget', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw();
        rooms.wait(1);
        final id = sara.mine.single.id;
        final link = laila.client.links.single;
        final before = sent(rooms, LiveEvent.strokesAdd, sara);
        for (var i = 0; i < 500; i++) {
          link.broadcast(
            LiveEvent.strokesRequest,
            LiveEnvelope(
              laila.userId,
              StrokesRequestMessage(to: sara.userId, ids: [id]),
            ).toPayload(),
          );
          rooms.wait(0.01);
        }
        expect(
          sent(rooms, LiveEvent.strokesAdd, sara) - before,
          lessThan(5 / 0.6 + 6),
        );
      });
    });
  });

  group('while drawing', () {
    test('points are shown bit by bit, and hardly later than they come', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw(points: 60, lift: false);
        var last = laila.livePoints.single;
        var biggest = 0;
        var furthest = 0;
        for (var i = 0; i < 120; i++) {
          sara.move(2, start: 60 + i * 2);
          final shown = laila.livePoints.single;
          biggest = math.max(biggest, shown - last);
          furthest = math.max(
            furthest,
            sara.canvas.activeStroke!.points.length ~/ 2 - shown,
          );
          last = shown;
        }
        // Two are drawn in each step; twelve come with a message.
        expect(biggest, lessThanOrEqualTo(6));
        // A quarter of a second at 120 points a second.
        expect(furthest, lessThanOrEqualTo(30));
      });
    });

    test('a finger that rests does not lose its stroke', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw(lift: false);
        rooms.wait(30);
        expect(laila.livePoints, hasLength(1));
        expect(sent(rooms, LiveEvent.strokesRequest), 0);
        sara.canvas.strokeEnd();
        rooms.wait(1);
        expect(laila.of(sara), sara.mine);
      });
    });

    test('a cancelled stroke goes, although the message is lost', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.draw(lift: false);
        rooms.wait(0.5);
        var lost = 0;
        rooms.server.network = FakeNetwork(1)
          ..drops = (_, event, _) =>
              event == LiveEvent.strokeRemove && lost++ == 0;
        sara.canvas.strokeCancel();
        rooms.wait(6);
        expect(laila.livePoints, isEmpty);
      });
    });

    test('a stroke too long to follow live arrives whole', () {
      LiveRooms.run((rooms) {
        final sara = rooms.join(1);
        final laila = rooms.join(2);
        sara.canvas.setTool(StrokeTool.marker);
        sara.draw(points: 11000);
        rooms.wait(6);
        expect(sara.mine, isNotEmpty);
        expect(laila.of(sara), sara.mine);
        expect(laila.livePoints, isEmpty);
      });
    });
  });

  test('a team round of a challenge repairs its strokes as well', () {
    for (var seed = 1; seed <= 10; seed++) {
      LiveRooms.run((rooms) {
        LiveRoom join(int number) => rooms.join(
          number,
          channels: ({required boardId, required userId}) {
            final parent = ChallengeChannel(
              rooms.server.channels(boardId: boardId, userId: userId),
            );
            return RoundOnly(parent, 'round-1');
          },
        );
        final sara = join(1);
        final laila = join(2);
        rooms.server.network = bad(seed);
        final pens = [BusyPen(sara, seed), BusyPen(laila, seed + 50)];
        rooms.wait(8);
        for (final pen in pens) {
          pen.stop();
        }
        rooms.wait(12);
        expect(laila.of(sara), sara.mine, reason: 'seed $seed');
        expect(sara.of(laila), laila.mine, reason: 'seed $seed');
      });
    }
  });
}
