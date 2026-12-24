import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/fake_supabase_realtime.dart';
import '../../helpers/ink_pixels.dart';
import '../../helpers/live_rooms.dart';
import '../../helpers/mock_rpc.dart';

List<String> _ids(Iterable<Stroke> strokes) => [for (final s in strokes) s.id];

/// Watches rooms while everybody draws.
class _Watch {
  _Watch(this.rooms, this.reason);

  final LiveRooms rooms;
  final String reason;

  /// The paint order each stroke had when it was first seen.
  final Map<String, int> orders = {};

  /// What was there when a stroke was finished, on the device of its author.
  final Map<String, Set<String>> under = {};

  /// Every stroke is where it always was, on every device.
  void look() {
    for (final room in rooms.open) {
      final painted = room.painted;
      for (final stroke in painted) {
        final order = orders.putIfAbsent(stroke.id, () => stroke.paintOrder!);
        if (stroke.paintOrder != order) {
          fail(
            '$reason: ${stroke.id} moved from $order to '
            '${stroke.paintOrder} on ${room.userId}',
          );
        }
      }
      expect(_ids(painted), _ids(inPaintOrder(painted)), reason: reason);
    }
  }

  void follow(LiveRoom room) {
    var known = room.mine.length;
    room.canvas.addListener(() {
      final mine = room.mine;
      if (mine.length > known && !under.containsKey(mine.last.id)) {
        final line = {
          for (final s in mine)
            if (s.paintOrder == mine.last.paintOrder) s.id,
        };
        final there = _ids(room.painted).toSet().difference(line);
        for (final id in line) {
          under.putIfAbsent(id, () => there);
        }
      }
      known = mine.length;
    });
  }
}

/// Whatever 2 to 4 members do at random, everybody ends with the same drawing,
/// and saving never changes one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  FakeNetwork bad(int seed) => FakeNetwork(
    seed,
    loss: 0.12,
    repeat: 0.1,
    minDelay: const Duration(milliseconds: 20),
    maxDelay: const Duration(milliseconds: 700),
  );

  /// Has [room] save, whatever goes wrong at first.
  void saveAll(LiveRooms rooms, LiveRoom room) {
    rooms.strokes.saveFailures.clear();
    rooms.strokes.lostResponses.clear();
    for (var i = 0; i < 5 && room.mine.isNotEmpty; i++) {
      unawaited(room.canvasSession.save());
      rooms.wait(0.5);
    }
    expect(room.mine, isEmpty);
  }

  /// A device that opens the board now, and the post of it.
  Future<void> expectSameElsewhere(
    List<Stroke> saved,
    List<String> painted,
    String reason,
  ) async {
    final fresh = DrawingDocument()
      ..loadCommitted(
        await fetchAllStrokes(
          FakeStrokesRepository()..boards['b'] = saved,
          'b',
        ),
      );
    expect(_ids(fresh.strokes), painted, reason: reason);
    // The rows of get_post_strokes, through the real repository.
    final server = MockRpc()
      ..answer = [for (final s in saved) s.toJson(includeSeq: true)];
    final post = await SupabaseCommunityRepository(server.client)
        .postStrokes('p');
    expect(_ids(post), painted, reason: reason);
    expect(post, fresh.strokes, reason: reason);
  }

  Future<void> run(int seed, {required bool pixels}) async {
    final reason = 'seed $seed';
    final random = math.Random(seed);
    final shots = <ui.Image>[];
    late List<String> painted;
    late List<Stroke> saved;
    LiveRooms.run((rooms) {
      final watch = _Watch(rooms, reason);
      final people = 2 + seed % 3;
      final drafts = [for (var i = 0; i < people; i++) MemoryDraftStore()];
      LiveRoom join(int i) {
        final room = rooms.join(i + 1, drafts: drafts[i]);
        watch.follow(room);
        return room;
      }

      BusyPen pen(int i) => BusyPen(
        rooms.open.firstWhere((r) => r.userId == 'user-${i + 1}'),
        random.nextInt(1 << 30),
        undoShare: 0.15,
        redoShare: 0.1,
        shapes: true,
      );
      final all = [for (var i = 0; i < people; i++) join(i)];
      rooms.server.network = bad(seed);
      final pens = [for (var i = 0; i < people; i++) pen(i)];

      var allConnected = 0;
      for (var step = 0; step < 80; step++) {
        rooms.wait(0.1);
        watch.look();
        final i = random.nextInt(people);
        switch (random.nextInt(40)) {
          case < 6:
            // Saves; sometimes that fails, or only the answer gets lost, and
            // the member tries again. (Not after an undo: whether the server
            // has a stroke whose answer got lost is only known after that.)
            final trouble = random.nextInt(8);
            if (trouble == 0) {
              rooms.strokes.saveFailures.add(BoardFailure.network);
            } else if (trouble == 1) {
              rooms.strokes.lostResponses.add(BoardFailure.network);
            }
            final before = _ids(all[i].painted);
            for (var times = trouble < 2 ? 2 : 1; times > 0; times--) {
              unawaited(all[i].canvasSession.save());
              rooms.time.flushMicrotasks();
              expect(_ids(all[i].painted), before, reason: reason);
            }
            rooms.strokes.saveFailures.clear();
            rooms.strokes.lostResponses.clear();
          case 6:
            // Back after 2.6 s at most, and joined a second later.
            allConnected = step + 40;
            all[i].client.dropConnection(
              back: Duration(milliseconds: 100 + random.nextInt(2500)),
            );
          case 7 when step >= allConnected:
            // Closes the app and opens it again: the draft is there. Not while
            // someone is not connected: when they also missed an undo right
            // before it, nobody tells them any more, and they keep that stroke
            // until they open the board again. Nor right after an undo: when
            // that gets lost and the stroke is still on its way, it arrives
            // after the others forgot what its author had drawn.
            if (pens[i].undoneAt case final at?
                when liveNow.difference(at) < const Duration(seconds: 2)) {
              break;
            }
            pens[i].stop();
            all[i].leave();
            rooms.wait(random.nextDouble());
            all[i] = join(i);
            pens[i] = pen(i);
        }
        watch.look();
      }
      for (final pen in pens) {
        pen.stop();
      }
      rooms.wait(20);
      watch.look();
      painted = _ids(all.first.painted);
      void lookAtAll() {
        for (final room in all) {
          expect(_ids(room.painted), painted, reason: reason);
          if (pixels) shots.add(room.screenshot());
        }
      }

      lookAtAll();
      for (final room in all) {
        saveAll(rooms, room);
        rooms.wait(8);
        lookAtAll();
      }
      saved = rooms.strokes.saved(kLiveBoard);
      expect(painted.length, greaterThan(people * 3), reason: reason);

      final place = {for (final (i, id) in painted.indexed) id: i};
      for (final MapEntry(key: id, value: below) in watch.under.entries) {
        final mine = place[id];
        if (mine == null) continue;
        for (final other in below) {
          expect(place[other] ?? -1, lessThan(mine), reason: reason);
        }
      }
    });
    await expectSameElsewhere(saved, painted, reason);
    if (shots.isEmpty) return;
    final first = await InkPixels.ofImage(shots.first);
    for (final shot in shots.skip(1)) {
      final other = await InkPixels.ofImage(shot);
      expect(first.differenceTo(other), 0, reason: reason);
    }
  }

  for (var from = 1; from <= 41; from += 10) {
    test(
      'any mess ends the same everywhere, seeds $from to ${from + 9}',
      () async {
        for (var seed = from; seed < from + 10; seed++) {
          await run(seed, pixels: seed % 5 == 0);
        }
      },
    );
  }

  test('with members on 1.3.1, all others still end the same', () async {
    for (var seed = 1; seed <= 15; seed++) {
      late List<String> painted;
      late List<Stroke> saved;
      LiveRooms.run((rooms) {
        final reason = 'seed $seed';
        final random = math.Random(seed);
        final all = [
          rooms.join(1),
          rooms.join(2, is131: true),
          rooms.join(3),
          if (seed.isEven) rooms.join(4, is131: true),
        ];
        rooms.server.network = FakeNetwork(
          seed,
          minDelay: const Duration(milliseconds: 20),
          maxDelay: const Duration(milliseconds: 60),
        );
        final pens = [
          for (final room in all)
            BusyPen(
              room,
              random.nextInt(1 << 30),
              undoShare: 0.15,
              brushes: false,
            ),
        ];
        final now = [
          for (final room in all)
            if (!room.is131) room,
        ];
        for (var step = 0; step < 80; step++) {
          rooms.wait(0.1);
          if (random.nextInt(7) > 0) continue;
          final room = all[random.nextInt(all.length)];
          final before = _ids(room.painted);
          unawaited(room.canvasSession.save());
          rooms.time.flushMicrotasks();
          if (!room.is131) expect(_ids(room.painted), before, reason: reason);
        }
        for (final pen in pens) {
          pen.stop();
        }
        rooms.wait(10);
        for (final room in all) {
          saveAll(rooms, room);
        }
        rooms.wait(10);
        saved = rooms.strokes.saved(kLiveBoard);
        painted = _ids(now.first.painted);
        for (final room in now) {
          expect(_ids(room.painted), painted, reason: reason);
        }
        for (final room in all) {
          expect(_ids(room.painted).toSet(), painted.toSet(), reason: reason);
        }
      });
      await expectSameElsewhere(saved, painted, 'seed $seed');
    }
  });
}
