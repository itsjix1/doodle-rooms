import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/challenge/application/challenge_session.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_strokes_repository.dart';

const _board = 'board-1';
const _versus = ChallengeOptions(mode: ChallengeMode.versus, minutes: 5);
const _team = ChallengeOptions(minutes: 5);

BoardMember _member(String id) => BoardMember(
  userId: id,
  role: id == 'user-1' ? BoardRole.admin : BoardRole.member,
  joinedAt: DateTime(2026),
  username: id.replaceAll('-', '_'),
  displayName: id,
  avatarColor: AppColors.pink,
);

/// One member's room.
class _Peer {
  _Peer(this.userId);

  final String userId;
  final drafts = MemoryDraftStore();
  final failures = <BoardFailure>[];
  late ChallengeSession session;

  ChallengeRound get round => session.round!;
  BoardCanvasSession get canvas => session.canvas!;

  /// Ids of every finished stroke on this member's paper.
  Set<String> get visible => {
    for (final s in canvas.canvas.document.committed) s.id,
    for (final s in canvas.canvas.document.pending) s.id,
  };

  /// Draws a line and returns the id of its stroke.
  String draw([math.Random? random]) {
    final x = random == null ? 40.0 : random.nextInt(200) + 20.0;
    final before = visible;
    canvas.canvas
      ..setViewportSize(const Size(300, 400))
      ..strokeStart(Offset(x, 50))
      ..strokeUpdate(Offset(x + 20, 80))
      ..strokeUpdate(Offset(x + 40, 60))
      ..strokeEnd();
    return visible.difference(before).single;
  }
}

/// A board whose members' devices share a fake server and live channel.
class _Game {
  _Game(this.time, {int members = 3, ChallengeOptions options = _team}) {
    memberIds.addAll([for (var i = 1; i <= members; i++) 'user-$i']);
    board = server.addBoard(
      _board,
      members: () => memberIds,
      admins: () => {'user-1'},
      options: options,
    );
  }

  final FakeAsync time;
  final server = FakeChallengeServer();
  final hub = FakeRealtimeHub();
  final memberIds = <String>{};
  late final FakeChallengeBoard board;
  final peers = <_Peer>[];

  List<BoardMember> get members => [for (final id in memberIds) _member(id)];

  _Peer open(String userId, {_Peer? again, bool readOnly = false}) {
    final peer = again ?? _Peer(userId);
    peer.session = ChallengeSession(
      boardId: _board,
      userId: userId,
      members: members,
      repository: server.as(userId),
      drafts: peer.drafts,
      channels: hub.open,
      readOnly: readOnly,
      random: math.Random(userId.hashCode),
      onFailure: peer.failures.add,
      // Like the room, which reads the board again.
      onMembersStale: () => Future(() {
        if (!peers.contains(peer)) return;
        if (memberIds.contains(userId)) peer.session.updateMembers(members);
      }),
    );
    if (!peers.contains(peer)) peers.add(peer);
    time.elapse(const Duration(milliseconds: 500));
    return peer;
  }

  List<_Peer> openAll() => [for (final id in memberIds.toList()) open(id)];

  void close(_Peer peer) {
    peers.remove(peer);
    peer.session.dispose();
  }

  void closeAll() {
    for (final peer in List.of(peers)) {
      close(peer);
    }
  }

  /// The admin starts the round.
  void start() {
    peers.first.session.start();
    time.elapse(const Duration(seconds: 1));
  }

  Duration get left => board.round.endsAt!.difference(server.now);

  /// Waits until [seconds] before the end of the round.
  void goTo(double seconds) =>
      time.elapse(left - Duration(milliseconds: (seconds * 1000).round()));
}

void _run(void Function(FakeAsync time) body) => fakeAsync((time) {
  time.elapse(const Duration(seconds: 1));
  body(time);
}, initialTime: DateTime(2026, 12, 19, 18));

const _strokeEvents = {
  LiveEvent.strokeBegin,
  LiveEvent.strokePoints,
  LiveEvent.strokeEnd,
  LiveEvent.strokeRemove,
  LiveEvent.strokesSaved,
  LiveEvent.strokesAdd,
  LiveEvent.strokesRequest,
  LiveEvent.syncRequest,
  LiveEvent.syncResponse,
  LiveEvent.cursor,
};

void main() {
  group('picking', () {
    test('everyone sees new ideas, votes and who is ready', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, c] = game.openAll();
        expect(a.round.phase, ChallengePhase.picking);
        expect(a.round.candidates, hasLength(1));

        a.session.addCard(mood: PromptMood.cozy);
        time.elapse(const Duration(seconds: 1));
        expect(c.round.candidates, hasLength(2));
        expect(c.round.candidates.last.mood, PromptMood.cozy);
        expect(c.round.candidates.last.authorId, 'user-1');

        b.session.addOwnIdea('  قطة\nتعزف  ');
        time.elapse(const Duration(seconds: 1));
        final idea = c.round.candidates.last;
        expect(idea.text('en'), 'قطة تعزف');

        c.session.vote(idea.id);
        b.session.setReady(ready: true);
        time.elapse(const Duration(seconds: 1));
        expect(a.round.prompt!.id, idea.id);
        expect(a.round.ready, {'user-2'});
        game.closeAll();
      });
    });

    test('the round starts for all when the last one is ready', () {
      _run((time) {
        final game = _Game(time);
        final peers = game.openAll();
        for (final peer in peers) {
          expect(peer.session.canvas, isNull);
          peer.session.setReady(ready: true);
        }
        time.elapse(const Duration(seconds: 1));
        for (final peer in peers) {
          expect(peer.round.phase, ChallengePhase.drawing);
          expect(peer.canvas.loadState, CanvasLoadState.ready);
          expect(peer.canvas.canvas.drawingEnabled, isTrue);
        }
        game.closeAll();
      });
    });

    test('a lost answer does not add an idea twice', () {
      _run((time) {
        final game = _Game(time);
        final a = game.open('user-1');
        var messages = 0;
        // The request arrives, its answer does not.
        game.server.dropsMessage = () => ++messages == 2;
        BoardFailure? failure = BoardFailure.unknown;
        a.session.addCard().then((f) => failure = f);
        time.elapse(const Duration(seconds: 2));
        expect(failure, isNull);
        expect(game.server.calls.where((c) => c == 'add'), hasLength(2));
        expect(game.board.round.candidates, hasLength(2));
        game.closeAll();
      });
    });

    test('a refused change says why and shows how things stand', () {
      _run((time) {
        final game = _Game(time);
        final b = game.open('user-2');
        // Someone starts the round, and the message about it is lost.
        game.server.as('user-1').start(b.round.id);
        BoardFailure? failure;
        b.session.addCard().then((f) => failure = f);
        time.elapse(const Duration(seconds: 1));
        expect(failure, BoardFailure.roundMoved);
        expect(b.round.phase, ChallengePhase.drawing);
        game.closeAll();
      });
    });

    test('a lost message is made up for after a while', () {
      _run((time) {
        final game = _Game(time);
        final b = game.open('user-2');
        game.server.as('user-1').addCandidate(b.round.id, candidateId: 'x');
        time.elapse(const Duration(seconds: 1));
        expect(b.round.candidates, hasLength(1));
        time.elapse(const Duration(seconds: 30));
        expect(b.round.candidates, hasLength(2));
        game.closeAll();
      });
    });

    test('a change made while offline is announced after rejoining', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.hub.channelOf('user-1').disconnect();
        a.session.addCard();
        time.elapse(const Duration(seconds: 1));
        expect(b.round.candidates, hasLength(1));
        game.hub.channelOf('user-1').connect();
        time.elapse(const Duration(seconds: 1));
        expect(b.round.candidates, hasLength(2));
        game.closeAll();
      });
    });

    test('messages that are made up change nothing', () {
      _run((time) {
        final game = _Game(time);
        final a = game.open('user-1');
        game.hub
          ..receiveMessage(
            _board,
            'user-2',
            const RoundChangedMessage(
              RoundChange.round,
              number: 9,
              revision: 99,
            ),
          )
          ..receive(_board, LiveEvent.roundChanged, {
            'v': 1,
            'u': 'user-2',
            'n': 'x',
          });
        time.elapse(const Duration(seconds: 1));
        expect(a.round.number, 1);
        expect(a.round.phase, ChallengePhase.picking);
        game.closeAll();
      });
    });

    test('failing to load can be tried again', () {
      _run((time) {
        final game = _Game(time);
        game.server.failures.addAll([
          BoardFailure.network,
          BoardFailure.network,
        ]);
        final a = game.open('user-1');
        expect(a.session.loadState, ChallengeLoadState.failed);
        expect(a.session.loadFailure, BoardFailure.network);
        game.server.failures.clear();
        a.session.refresh();
        time.elapse(const Duration(milliseconds: 10));
        expect(a.session.loadState, ChallengeLoadState.ready);
        game.closeAll();
      });
    });
  });

  group('the clock', () {
    test('counts by the time of the server, not of the device', () {
      _run((time) {
        final game = _Game(time);
        game.server
          ..clockOffset = const Duration(minutes: -47)
          ..latency = () => const Duration(milliseconds: 150);
        final a = game.open('user-1');
        time.elapse(const Duration(seconds: 2));
        a.session.start();
        time.elapse(const Duration(seconds: 10));
        expect(a.session.secondsLeft.value, isNotNull);
        expect(
          a.session.secondsLeft.value! - game.left.inMilliseconds / 1000,
          inInclusiveRange(-0.2, 1.2),
        );
        game.closeAll();
      });
    });

    test('goes down by a second each second', () {
      _run((time) {
        final game = _Game(time);
        final a = game.openAll().first;
        final seen = <int?>[];
        a.session.secondsLeft.addListener(
          () => seen.add(a.session.secondsLeft.value),
        );
        game.start();
        game.goTo(290);
        expect(seen.first, 300);
        expect(seen.take(10), [for (var s = 300; s > 290; s--) s]);
        game.closeAll();
      });
    });

    test('a device whose clock is ahead waits for the server', () {
      _run((time) {
        final game = _Game(time);
        final peers = game.openAll();
        game.start();
        game.goTo(20);
        // The server's clock was set back a little: the round lasts longer
        // than the devices think.
        game.server.clockOffset = const Duration(seconds: -8);
        time.elapse(const Duration(seconds: 24));
        expect(game.board.round.phase, ChallengePhase.drawing);
        for (final peer in peers) {
          expect(peer.round.phase, ChallengePhase.drawing);
        }
        time.elapse(const Duration(seconds: 10));
        for (final peer in peers) {
          expect(peer.round.phase, ChallengePhase.reveal);
        }
        game.closeAll();
      });
    });

    test('when the time is over drawing stops, and the reveal follows', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.start();
        game.goTo(1);
        // Still under the finger when the time is over.
        a.canvas.canvas
          ..setViewportSize(const Size(300, 400))
          ..strokeStart(const Offset(40, 40))
          ..strokeUpdate(const Offset(90, 90));
        game.goTo(-0.5);
        expect(a.session.secondsLeft.value, 0);
        expect(a.canvas.canvas.drawingEnabled, isFalse);
        expect(game.board.strokesOf(1), hasLength(1), reason: 'it is kept');
        expect(game.board.round.phase, ChallengePhase.drawing);

        game.goTo(-4);
        for (final peer in [a, b]) {
          expect(peer.round.phase, ChallengePhase.reveal);
          expect(peer.session.canvas, isNull);
          expect(peer.session.secondsLeft.value, isNull);
          expect(
            peer.session.artOf(peer.round.id)!.strokesOf(null),
            hasLength(1),
          );
        }
        expect(a.failures, isEmpty);
        game.closeAll();
      });
    });
  });

  group('team rounds', () {
    test('everyone sees every stroke while it is drawn', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, c] = game.openAll();
        game.start();
        final ids = {a.draw(), b.draw(), c.draw()};
        time.elapse(const Duration(milliseconds: 200));
        for (final peer in [a, b, c]) {
          expect(peer.visible, ids);
        }
        game.closeAll();
      });
    });

    test('strokes save themselves, all but the last five', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.start();
        for (var i = 0; i < 5; i++) {
          a.draw();
        }
        time.elapse(const Duration(seconds: 5));
        expect(game.board.strokesOf(1), isEmpty);
        for (var i = 0; i < 7; i++) {
          a.draw();
        }
        time.elapse(const Duration(seconds: 5));
        expect(game.board.strokesOf(1), hasLength(7));
        expect(a.canvas.unsavedCount, 5);

        // The last ones can still be undone, for everyone.
        for (var i = 0; i < 5; i++) {
          a.canvas.canvas.undo();
        }
        expect(a.canvas.canvas.canUndo, isFalse);
        time.elapse(const Duration(seconds: 1));
        expect(b.visible, hasLength(7));
        game.closeAll();
      });
    });

    test('saving goes on after a connection problem', () {
      _run((time) {
        final game = _Game(time);
        final a = game.openAll().first;
        game.start();
        for (var i = 0; i < 8; i++) {
          a.draw();
        }
        game.server.failures.add(BoardFailure.network);
        time.elapse(const Duration(seconds: 10));
        expect(game.board.strokesOf(1), hasLength(3));
        game.closeAll();
      });
    });

    test('someone who joins late gets everything', () {
      _run((time) {
        final game = _Game(time, members: 2);
        final [a, b] = game.openAll();
        game.start();
        final ids = {for (var i = 0; i < 9; i++) a.draw(), b.draw()};
        time.elapse(const Duration(seconds: 4));
        game.memberIds.add('user-3');
        final c = game.open('user-3');
        time.elapse(const Duration(seconds: 2));
        expect(c.round.phase, ChallengePhase.drawing);
        expect(c.session.secondsLeft.value, a.session.secondsLeft.value);
        expect(c.visible, ids);
        expect(a.session.members, hasLength(3));
        game.closeAll();
      });
    });

    test('a majority gets more time in the last two minutes', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, c] = game.openAll();
        game.start();
        BoardFailure? failure;
        a.session.voteExtension().then((f) => failure = f);
        time.elapse(const Duration(seconds: 1));
        expect(failure, BoardFailure.extensionNotAvailable);

        game.goTo(60);
        a.session.voteExtension();
        time.elapse(const Duration(seconds: 1));
        expect(c.round.extensionVotes, {'user-1'});
        b.session.voteExtension();
        time.elapse(const Duration(seconds: 1));
        for (final peer in [a, b, c]) {
          expect(peer.round.extended, isTrue);
          expect(peer.session.secondsLeft.value, 300 + 58);
        }
        game.closeAll();
      });
    });

    test('more time in the last moment lets everyone draw on', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, c] = game.openAll();
        game.start();
        game.goTo(0.4);
        a.session.voteExtension();
        // The vote arrives in time, the news of it only after the end.
        game.server.latency = () => const Duration(milliseconds: 300);
        b.session.voteExtension();
        time.elapse(const Duration(milliseconds: 500));
        expect(c.session.secondsLeft.value, 0);
        expect(c.canvas.canvas.drawingEnabled, isFalse);
        time.elapse(const Duration(seconds: 2));
        expect(c.session.secondsLeft.value, greaterThan(290));
        expect(c.canvas.canvas.drawingEnabled, isTrue);
        game.closeAll();
      });
    });

    test('each round starts with a fresh canvas', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.start();
        a.draw();
        game.goTo(-5);
        a.session.nextRound(_team);
        time.elapse(const Duration(seconds: 1));
        expect(b.round.number, 2);
        expect(b.round.phase, ChallengePhase.picking);
        game.start();
        expect(a.visible, isEmpty);
        expect(b.visible, isEmpty);
        final id = b.draw();
        time.elapse(const Duration(seconds: 1));
        expect(a.visible, {id});
        game.closeAll();
      });
    });
  });

  group('versus rounds', () {
    test('nothing that is drawn reaches the others before the reveal', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, c] = game.openAll();
        game.start();
        final ids = {for (var i = 0; i < 9; i++) a.draw()};
        time.elapse(const Duration(seconds: 5));
        game.goTo(1);
        ids.add(a.draw());
        game.goTo(-2);

        expect(b.visible, isEmpty);
        expect(c.visible, isEmpty);
        for (final message in game.hub.sent) {
          expect(_strokeEvents, isNot(contains(message.event)));
          final payload = jsonEncode(message.payload);
          for (final id in ids) {
            expect(payload, isNot(contains(id)));
          }
        }
        // Nor does the server give them away.
        List<Object?>? answer;
        game.server.as('user-2').fetchRoundStrokes(a.round.id).then((s) {
          answer = s;
        });
        time.flushMicrotasks();
        expect(answer, isEmpty);

        game.goTo(-5);
        final drawing = b.round.drawingOf('user-1')!;
        expect(b.round.phase, ChallengePhase.reveal);
        expect({
          for (final s in b.session.artOf(b.round.id)!.strokesOf(drawing.id))
            s.id,
        }, ids);
        game.closeAll();
      });
    });

    test('of a shape they only see that someone is drawing', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, _] = game.openAll();
        game.start();
        a.canvas.canvas.setShape(CanvasShape.circle);
        final id = a.draw();
        a.canvas.canvas
          ..strokeStart(const Offset(40, 50))
          ..strokeUpdate(const Offset(140, 180));
        time.elapse(const Duration(seconds: 4));
        expect(b.visible, isEmpty);
        a.canvas.canvas.strokeCancel();
        for (final message in game.hub.sent) {
          expect(_strokeEvents, isNot(contains(message.event)));
          expect(jsonEncode(message.payload), isNot(contains(id)));
        }
        expect(game.hub.sentPayloads(LiveEvent.drawingPresence), hasLength(1));

        game.goTo(-5);
        final drawing = b.round.drawingOf('user-1')!;
        final shown = b.session.artOf(b.round.id)!.strokesOf(drawing.id);
        expect(shown.single.id, id);
        expect(shown.single.shape, isTrue);
        game.closeAll();
      });
    });

    test('the others see that someone is drawing, for a while', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, c] = game.openAll();
        game.start();
        a.draw();
        a.draw();
        time.elapse(const Duration(milliseconds: 100));
        expect(b.session.drawingIds.value, {'user-1'});
        expect(a.session.drawingIds.value, isEmpty);
        expect(
          game.hub.sentPayloads(LiveEvent.drawingPresence),
          hasLength(1),
          reason: 'not for every stroke',
        );
        time.elapse(const Duration(seconds: 3));
        a.draw();
        time.elapse(const Duration(seconds: 3));
        expect(c.session.drawingIds.value, {'user-1'});
        time.elapse(const Duration(seconds: 3));
        expect(c.session.drawingIds.value, isEmpty);

        // Someone who leaves is not drawing.
        a.draw();
        time.elapse(const Duration(milliseconds: 100));
        game.close(a);
        time.elapse(const Duration(milliseconds: 100));
        expect(b.session.drawingIds.value, isEmpty);
        game.closeAll();
      });
    });

    test('badges reach everyone, each only once', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, c] = game.openAll();
        game.start();
        a.draw();
        b.draw();
        game.goTo(-5);
        final ofA = c.round.drawingOf('user-1')!;
        final ofB = c.round.drawingOf('user-2')!;
        c.session.giveBadge(ofA.id, ChallengeBadge.funny);
        time.elapse(const Duration(seconds: 1));
        expect(a.round.drawingOf('user-1')!.count(ChallengeBadge.funny), 1);
        expect(b.round.badgeFrom('user-3', ChallengeBadge.funny)!.id, ofA.id);
        BoardFailure? failure;
        c.session
            .giveBadge(ofB.id, ChallengeBadge.funny)
            .then((f) => failure = f);
        time.elapse(const Duration(seconds: 1));
        expect(failure, BoardFailure.badgeAlreadyGiven);
        game.closeAll();
      });
    });
  });

  group('leaving and coming back', () {
    test('what was drawn offline is still there, and saved', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final a = game.openAll().first;
        game.start();
        final ids = {for (var i = 0; i < 3; i++) a.draw()};
        time.elapse(const Duration(seconds: 1));
        game.close(a);
        expect(a.drafts.drafts, hasLength(1));

        game.open('user-1', again: a);
        expect(a.visible, ids);
        a.session.saveNow();
        time.elapse(const Duration(seconds: 1));
        expect(game.board.strokesOf(1), hasLength(3));
        expect(a.drafts.drafts, isEmpty);
        game.closeAll();
      });
    });

    test('a draft of an earlier round is dropped', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, _] = game.openAll();
        game.start();
        a.draw();
        time.elapse(const Duration(seconds: 1));
        game.close(a);
        game.goTo(-5);
        expect(b.round.phase, ChallengePhase.reveal);
        expect(a.drafts.drafts, hasLength(1));
        game.open('user-1', again: a);
        expect(a.drafts.drafts, isEmpty);
        game.closeAll();
      });
    });

    test('strokes that could not be saved in time are owned up to', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.start();
        game.goTo(2);
        a.draw();
        // Only this device is offline.
        game.server.dropsMessage = () => game.server.calls.last == 'save';
        game.goTo(-6);
        game.server.dropsMessage = null;
        time.elapse(const Duration(seconds: 3));
        expect(a.round.phase, ChallengePhase.reveal);
        expect(a.failures, [BoardFailure.roundTimeOver]);
        expect(b.failures, isEmpty);
        expect(a.drafts.drafts, isEmpty);
        game.closeAll();
      });
    });

    test('a member who leaves the board does not hold up the round', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, c] = game.openAll();
        a.session.setReady(ready: true);
        b.session.setReady(ready: true);
        time.elapse(const Duration(seconds: 1));
        expect(a.round.phase, ChallengePhase.picking);

        game.memberIds.remove('user-3');
        game.board.memberLeft('user-3');
        c.session.sendMemberRemoved('user-3');
        game.close(c);
        time.elapse(const Duration(seconds: 1));
        expect(a.round.phase, ChallengePhase.drawing);
        expect(b.round.phase, ChallengePhase.drawing);
        game.closeAll();
      });
    });

    test('saves when the app goes to the background', () {
      _run((time) {
        final game = _Game(time);
        final a = game.openAll().first;
        game.start();
        a.draw();
        a.session.appPaused();
        time.elapse(const Duration(milliseconds: 100));
        expect(game.board.strokesOf(1), hasLength(1));
        game.closeAll();
      });
    });
  });

  group('a finished board', () {
    test('stops the round and shows every round that was drawn', () {
      _run((time) {
        final game = _Game(time, options: _versus);
        final [a, b, _] = game.openAll();
        game.start();
        a.draw();
        game.goTo(-5);
        a.session.nextRound(_team);
        time.elapse(const Duration(seconds: 1));
        game.start();
        b.draw();
        b.session.saveNow();
        time.elapse(const Duration(seconds: 1));

        game.board.close();
        for (final peer in game.peers) {
          peer.session.finish();
        }
        time.elapse(const Duration(seconds: 1));
        expect(a.session.canvas, isNull);
        expect(a.session.status, LiveStatus.closed);
        expect(a.session.history!.map((r) => r.number), [1, 2]);
        expect(a.session.addCard(), completion(BoardFailure.boardClosed));

        // Opened later, the same.
        final viewer = game.open('user-2', readOnly: true);
        expect(viewer.session.history, hasLength(2));
        for (final round in viewer.session.history!) {
          viewer.session.loadArt(round);
        }
        time.elapse(const Duration(seconds: 1));
        final [first, second] = viewer.session.history!;
        expect(
          viewer.session.artOf(first.id)!.strokesOf(first.drawings.single.id),
          hasLength(1),
        );
        expect(viewer.session.artOf(second.id)!.strokesOf(null), hasLength(1));
        game.closeAll();
      });
    });

    test('drawings that failed to load can be tried again', () {
      _run((time) {
        final game = _Game(time);
        final [a, b, _] = game.openAll();
        game.start();
        a.draw();
        game.goTo(-5);
        game.board.close();
        b.session.finish();
        time.elapse(const Duration(seconds: 1));
        final viewer = game.open('user-3', readOnly: true);
        final round = viewer.session.history!.single;
        game.server.failures.add(BoardFailure.network);
        viewer.session.loadArt(round);
        time.elapse(const Duration(seconds: 1));
        expect(viewer.session.artOf(round.id)!.failure, BoardFailure.network);
        viewer.session.loadArt(round);
        time.elapse(const Duration(seconds: 1));
        expect(viewer.session.artOf(round.id)!.ready, isTrue);
        game.closeAll();
      });
    });
  });

  // Members do whatever they can, on slow connections that lose messages, and
  // must still agree on every round and every drawing.
  test('random games of three members end up the same for everyone', () {
    for (var seed = 0; seed < 25; seed++) {
      _run((time) {
        final random = math.Random(seed);
        final game = _Game(time, options: random.nextBool() ? _team : _versus);
        game.server
          ..clockOffset = Duration(seconds: random.nextInt(600) - 300)
          ..latency = () => Duration(milliseconds: random.nextInt(250));
        final peers = game.openAll();
        final kept = <int, Map<String, Set<String>>>{};

        void pause([int max = 900]) =>
            time.elapse(Duration(milliseconds: random.nextInt(max)));

        void dropSomeone() {
          final channel = game.hub.channelOf(peers[random.nextInt(3)].userId);
          channel.disconnect();
          pause();
          channel.connect();
        }

        for (var number = 1; number <= 3; number++) {
          // Picking.
          for (var step = 0; step < 12; step++) {
            final peer = peers[random.nextInt(3)];
            final candidates = peer.round.candidates;
            switch (random.nextInt(6)) {
              case 0:
                peer.session.addCard();
              case 1:
                peer.session.addOwnIdea('فكرة $step');
              case 2 || 3:
                peer.session.vote(
                  candidates[random.nextInt(candidates.length)].id,
                );
              case 4:
                peer.session.setReady(ready: random.nextBool());
              case _:
                dropSomeone();
            }
            pause();
          }
          time.elapse(const Duration(seconds: 2));
          peers.first.session.start();
          time.elapse(const Duration(seconds: 3));
          final server = game.board.round;
          expect(server.phase, ChallengePhase.drawing, reason: 'seed $seed');
          final winner = server.candidates
              .map((c) => c.votes.length)
              .reduce(math.max);
          expect(
            server.candidateId,
            server.candidates.firstWhere((c) => c.votes.length == winner).id,
          );

          // Drawing, with everything on the way getting lost now and then.
          final sentBefore = game.hub.sent.length;
          final drawn = kept[number] = {
            for (final peer in peers) peer.userId: <String>{},
          };
          for (var step = 0; step < 40; step++) {
            final peer = peers[random.nextInt(3)];
            game.server.dropsMessage = random.nextInt(4) == 0
                ? () => random.nextInt(3) == 0
                : null;
            switch (random.nextInt(10)) {
              case 0 when peer.canvas.canvas.canUndo:
                final last = peer.canvas.canvas.document.unsaved.last.id;
                peer.canvas.canvas.undo();
                drawn[peer.userId]!.remove(last);
              case 1:
                dropSomeone();
              case 2 when !server.isVersus:
                peer.session.voteExtension();
              case _:
                drawn[peer.userId]!.add(peer.draw(random));
            }
            pause(4000);
          }
          game.server.dropsMessage = null;
          if (server.isVersus) {
            for (final message in game.hub.sent.skip(sentBefore)) {
              expect(_strokeEvents, isNot(contains(message.event)));
            }
          }
          game.goTo(1);
          if (!game.board.round.extended && !server.isVersus) {
            // Two of three want more time, at the last moment.
            peers[0].session.voteExtension();
            peers[1].session.voteExtension();
            time.elapse(const Duration(seconds: 3));
            if (game.left > Duration.zero) {
              final peer = peers[random.nextInt(3)];
              drawn[peer.userId]!.add(peer.draw(random));
              game.goTo(1);
            }
          }
          final onCanvas = [
            for (final peer in peers)
              [for (final s in peer.canvas.canvas.document.strokes) s.id],
          ];
          game.goTo(-6);

          // Everyone sees the same reveal, with everything that was drawn, in
          // the order in which it was painted while they were drawing.
          for (final (i, peer) in peers.indexed) {
            final reason = 'seed $seed, round $number, ${peer.userId}';
            final round = peer.round;
            expect(round.phase, ChallengePhase.reveal, reason: reason);
            expect(peer.failures, isEmpty, reason: reason);
            final art = peer.session.artOf(round.id)!;
            expect(art.ready, isTrue, reason: reason);
            final revealed = [
              for (final s in art.strokesOf(
                round.isVersus ? round.drawingOf(peer.userId)?.id : null,
              ))
                s.id,
            ];
            expect(
              revealed.where(onCanvas[i].contains),
              onCanvas[i].where(revealed.contains),
              reason: reason,
            );
            if (round.isVersus) {
              for (final MapEntry(:key, :value) in drawn.entries) {
                final drawing = round.drawingOf(key);
                expect(
                  {
                    if (drawing != null)
                      for (final s in art.strokesOf(drawing.id)) s.id,
                  },
                  value,
                  reason: '$reason sees the drawing of $key',
                );
              }
            } else {
              expect(
                {for (final s in art.strokesOf(null)) s.id},
                drawn.values.expand((ids) => ids).toSet(),
                reason: reason,
              );
            }
          }

          // Badges, some of them not allowed.
          for (var step = 0; step < 10; step++) {
            final peer = peers[random.nextInt(3)];
            final drawings = peer.round.drawings;
            if (drawings.isEmpty) break;
            peer.session.giveBadge(
              drawings[random.nextInt(drawings.length)].id,
              ChallengeBadge.values[random.nextInt(4)],
            );
            pause();
          }
          time.elapse(const Duration(seconds: 3));
          final result = game.board.round;
          for (final drawing in result.drawings) {
            expect(
              drawing.badges.where((b) => b.giverId == drawing.authorId),
              isEmpty,
            );
          }
          for (final peer in peers) {
            expect(peer.round.revision, result.revision);
            expect(
              [
                for (final d in peer.round.drawings)
                  [for (final b in d.badges) (d.id, b.badge, b.giverId)],
              ],
              [
                for (final d in result.drawings)
                  [for (final b in d.badges) (d.id, b.badge, b.giverId)],
              ],
            );
          }
          peers.first.session.nextRound(random.nextBool() ? _team : _versus);
          time.elapse(const Duration(seconds: 2));
          for (final peer in peers) {
            expect(peer.round.number, number + 1, reason: 'seed $seed');
          }
        }
        game.closeAll();
      });
    }
  });
}
