import 'dart:math' as math;
import 'dart:ui';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_strokes_repository.dart';

const _board = 'board-1';

BoardMember _member(String id, String name) => BoardMember(
  userId: id,
  role: BoardRole.member,
  joinedAt: DateTime(2026),
  username: id.replaceAll('-', '_'),
  displayName: name,
  avatarColor: AppColors.pink,
);

final _sara = _member('user-1', 'سارة');
final _laila = _member('user-2', 'ليلى');
final _omar = _member('user-3', 'عمر');
final _stranger = _member('user-9', 'غريب');

String _uuid() => const Uuid().v4();

Stroke _pen(List<double> points, {String? id}) => Stroke(
  id: id ?? _uuid(),
  tool: StrokeTool.pen,
  color: const Color(0xFF1E1E24),
  width: 8,
  points: points,
);

/// One member's room: a canvas session and its live session.
class _Peer {
  _Peer(this.canvasSession, this.live);

  final BoardCanvasSession canvasSession;
  final BoardLiveSession live;
  int stale = 0;
  int votes = 0;
  int doubts = 0;

  DrawingDocument get document => canvasSession.canvas.document;

  /// Draws a line through screen [points] (the view shows the canvas at a
  /// quarter size: logical = screen x 4).
  void draw(List<Offset> points, {bool lift = true}) {
    final canvas = canvasSession.canvas..strokeStart(points.first);
    for (final p in points.skip(1)) {
      canvas.strokeUpdate(p);
    }
    if (lift) canvas.strokeEnd();
  }

  void dispose() {
    live.dispose();
    canvasSession.dispose();
  }
}

void main() {
  late FakeStrokesRepository server;
  late FakeRealtimeHub hub;
  final peers = <_Peer>[];

  setUp(() {
    server = FakeStrokesRepository();
    hub = FakeRealtimeHub();
    peers.clear();
  });

  /// Opens the room for [me] with [members] (everyone by default) and
  /// waits until it is loaded and joined.
  Future<_Peer> join(
    WidgetTester tester,
    BoardMember me, {
    List<BoardMember>? members,
    int seed = 1,
  }) async {
    final canvasSession = BoardCanvasSession(
      boardId: _board,
      userId: me.userId,
      strokes: server,
      drafts: MemoryDraftStore(),
    );
    canvasSession.canvas.setViewportSize(const Size(270, 360));
    late _Peer peer;
    final live = BoardLiveSession(
      boardId: _board,
      me: me,
      members: members ?? [_sara, _laila, _omar],
      canvasSession: canvasSession,
      strokes: server,
      channels: hub.open,
      onMembersStale: () => peer.stale++,
      onVotesChanged: () => peer.votes++,
      onMembershipDoubt: () => peer.doubts++,
      random: math.Random(seed),
    );
    peer = _Peer(canvasSession, live);
    peers.add(peer);
    await canvasSession.load();
    // Joined, and the others' sync answers are in.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return peer;
  }

  /// Lets messages, timers and sync answers run.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    for (final peer in peers) {
      peer.dispose();
    }
    await tester.pump(const Duration(seconds: 3));
  }

  final line = [
    const Offset(20, 20),
    const Offset(40, 30),
    const Offset(60, 50),
    const Offset(80, 60),
  ];

  testWidgets(
    'streams a stroke while it is drawn and finishes it the same way',
    (tester) async {
      final sara = await join(tester, _sara);
      final laila = await join(tester, _laila);
      expect(sara.live.status, LiveStatus.connected);

      sara.draw(line, lift: false);
      await settle(tester);

      // In progress on Laila's screen, not in her document yet.
      final active = laila.canvasSession.canvas.remoteActive;
      expect(active, hasLength(1));
      expect(
        active.single.points,
        sara.canvasSession.canvas.activeStroke!.points,
      );
      expect(laila.document.remote, isEmpty);

      sara.canvasSession.canvas.strokeEnd();
      await tester.pump();

      expect(laila.canvasSession.canvas.remoteActive, isEmpty);
      // The very same stroke: id, points (simplified the same way) and style.
      expect(laila.document.remote, sara.document.unsaved);
      expect(
        laila.document.remoteAuthorOf(sara.document.unsaved.single.id),
        _sara.userId,
      );
      await finish(tester);
    },
  );

  testWidgets(
    'sends points ten times a second, each time with the last ones again',
    (tester) async {
      final sara = await join(tester, _sara);
      await join(tester, _laila);
      final canvas = sara.canvasSession.canvas
        ..strokeStart(const Offset(10, 10));
      for (var i = 1; i <= 40; i++) {
        canvas.strokeUpdate(Offset(10.0 + i * 3, 10.0 + i));
        // A point every 10 ms.
        await tester.pump(const Duration(milliseconds: 10));
      }
      canvas.strokeEnd();
      await tester.pump();

      final batches = hub.sentPayloads(
        LiveEvent.strokePoints,
        userId: _sara.userId,
      );
      expect(
        batches.length,
        inInclusiveRange(3, 5),
        reason: 'about one per 100 ms',
      );
      final begin = hub
          .sentPayloads(LiveEvent.strokeBegin, userId: _sara.userId)
          .single;
      // Each batch starts where the previous one started, and goes on after it.
      var start = 0;
      var next = (begin['p'] as List).length ~/ 2;
      for (final batch in batches) {
        expect(batch['i'], start);
        start = next;
        next = (batch['i'] as int) + (batch['p'] as List).length ~/ 2;
        expect(next, greaterThan(start));
      }
      await settle(tester);
      final end = hub
          .sentPayloads(LiveEvent.strokeEnd, userId: _sara.userId)
          .single;
      // And where the finger was lifted.
      expect(end['n'], 42);
      expect(end['s'], [sara.document.unsaved.single.toJson()]);
      expect(hub.sentPayloads(LiveEvent.cursor), isEmpty);
      await finish(tester);
    },
  );

  testWidgets('a cursor follows the pen and fades after it stops', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);

    sara.draw(line, lift: false);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final cursor = laila.live.cursors.single;
    expect(cursor.userId, _sara.userId);
    expect(cursor.visible, isTrue);
    // At the pen, in logical units.
    final points = sara.canvasSession.canvas.activeStroke!.points;
    expect(cursor.position, Offset(points[points.length - 2], points.last));

    sara.canvasSession.canvas.strokeEnd();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(laila.live.cursors.single.visible, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    expect(laila.live.cursors, isEmpty);
    // The points said where the pen was.
    expect(hub.sentPayloads(LiveEvent.cursor), isEmpty);
    await finish(tester);
  });

  testWidgets('undo, redo and discard reach the others', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.draw(line);
    sara.draw([const Offset(100, 100), const Offset(120, 140)]);
    await settle(tester);
    expect(laila.document.remote, hasLength(2));

    sara.canvasSession.canvas.undo();
    await settle(tester);
    expect(laila.document.remote, sara.document.unsaved);
    expect(hub.sentPayloads(LiveEvent.strokeRemove), hasLength(1));

    final added = hub.sentPayloads(LiveEvent.strokesAdd).length;
    sara.canvasSession.canvas.redo();
    await settle(tester);
    expect(
      laila.document.remote.map((s) => s.id),
      sara.document.unsaved.map((s) => s.id),
    );
    expect(hub.sentPayloads(LiveEvent.strokesAdd), hasLength(added + 1));

    await sara.canvasSession.discardUnsaved();
    await settle(tester);
    expect(laila.document.remote, isEmpty);
    await finish(tester);
  });

  testWidgets('saved strokes are committed everywhere, where they were', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.draw(line);
    laila.draw([const Offset(200, 200), const Offset(220, 230)]);
    sara.draw([const Offset(100, 100), const Offset(120, 140)]);
    await settle(tester);

    expect(await laila.canvasSession.save(), isNull);
    expect(await sara.canvasSession.save(), isNull);
    await settle(tester);

    final saved = server.saved(_board);
    expect(saved, hasLength(3));
    for (final peer in [sara, laila]) {
      expect(
        peer.document.committed,
        inPaintOrder(saved),
        reason: 'the strokes of the server, as they are painted',
      );
      expect(peer.document.pendingCount, 0);
    }
    expect(hub.sentPayloads(LiveEvent.strokesSaved), hasLength(2));
    await finish(tester);
  });

  testWidgets('the live layer keeps arrival order, local and remote together', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    laila.draw([const Offset(10, 10), const Offset(30, 30)]);
    await settle(tester);
    sara.draw(line);
    await settle(tester);
    laila.draw([const Offset(50, 10), const Offset(70, 30)]);
    await settle(tester);

    final mine = laila.document.unsaved;
    final theirs = laila.document.remote.single;
    expect(laila.document.pending.map((s) => s.id), [
      mine[0].id,
      theirs.id,
      mine[1].id,
    ]);
    await finish(tester);
  });

  testWidgets('duplicates are ignored by stroke id everywhere', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.draw(line);
    await settle(tester);
    final stroke = sara.document.unsaved.single;

    // The same stroke again, whole, twice, and its end again.
    hub
      ..receiveMessage(_board, _sara.userId, StrokesAddMessage([stroke]))
      ..receiveMessage(_board, _sara.userId, StrokesAddMessage([stroke]))
      ..receiveMessage(
        _board,
        _sara.userId,
        StrokeEndMessage(id: stroke.id, count: 4),
      );
    await settle(tester);
    expect(laila.document.remote, [stroke]);

    await sara.canvasSession.save();
    await settle(tester);
    final seq = sara.document.committed.single.seq!;
    hub.receiveMessage(
      _board,
      _sara.userId,
      StrokesSavedMessage({stroke.id: seq}),
    );
    // A late stroke_begin for a stroke that is already saved.
    hub.receiveMessage(
      _board,
      _sara.userId,
      StrokeBeginMessage(
        id: stroke.id,
        tool: StrokeTool.pen,
        color: stroke.color,
        width: 8,
      ),
    );
    await settle(tester);
    expect(laila.document.committed, [stroke.withSeq(seq)]);
    expect(laila.document.remote, isEmpty);
    expect(laila.canvasSession.canvas.remoteActive, isEmpty);
    await finish(tester);
  });

  testWidgets('a remote eraser becomes the same saved stroke', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.canvasSession.canvas.setTool(StrokeTool.eraser);
    sara.draw(line);
    await settle(tester);
    final eraser = laila.document.remote.single;
    expect(eraser.tool, StrokeTool.eraser);
    expect(eraser, sara.document.unsaved.single);
    await sara.canvasSession.save();
    await settle(tester);
    expect(laila.document.committed.single.tool, StrokeTool.eraser);
    expect(laila.document.committed, server.saved(_board));
    await finish(tester);
  });

  testWidgets('gap repair after reconnecting fetches what was missed', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    final lailaChannel = hub.channelOf(_laila.userId);

    lailaChannel.disconnect();
    await tester.pump();
    expect(laila.live.status, LiveStatus.reconnecting);

    // Saved while Laila was away: by Sara (whose message Laila misses) and
    // by someone else straight on the server.
    sara.draw(line);
    await sara.canvasSession.save();
    server.seed(_board, [
      _pen([5, 5, 50, 50]),
    ]);
    await settle(tester);
    expect(laila.document.committed, isEmpty);

    final fetchesBefore = server.fetchCalls.length;
    lailaChannel.connect();
    await settle(tester);

    expect(laila.live.status, LiveStatus.connected);
    expect(server.fetchCalls.length, greaterThan(fetchesBefore));
    expect(server.fetchCalls.last.afterSeq, 0);
    expect(laila.document.committed, server.saved(_board));

    // Again: only what came after the last seq read, no duplicates.
    lailaChannel
      ..disconnect()
      ..connect();
    await settle(tester);
    expect(server.fetchCalls.last.afterSeq, server.saved(_board).last.seq);
    expect(laila.document.committed, server.saved(_board));
    await finish(tester);
  });

  testWidgets('a save of strokes never seen here fetches them', (tester) async {
    final laila = await join(tester, _laila);
    final saved = server.seed(_board, [
      _pen([5, 5, 50, 50]),
    ]);
    hub.receiveMessage(
      _board,
      _sara.userId,
      StrokesSavedMessage({saved.single.id: saved.single.seq!}),
    );
    await settle(tester);
    expect(laila.document.committed, saved);
    await finish(tester);
  });

  testWidgets('a late joiner gets unsaved strokes; each member answers once', (
    tester,
  ) async {
    final sara = await join(tester, _sara, seed: 1);
    final omar = await join(tester, _omar, seed: 2);
    sara.draw(line);
    sara.draw([const Offset(100, 100), const Offset(130, 120)], lift: false);
    await settle(tester);

    final laila = await join(tester, _laila);
    final request = hub
        .sentPayloads(LiveEvent.syncRequest, userId: _laila.userId)
        .single;
    // The request arrives twice (a retry); answers still come once.
    hub.receive(_board, LiveEvent.syncRequest, request);
    await settle(tester);

    final responses = hub.sentPayloads(LiveEvent.syncResponse);
    expect(responses, hasLength(1), reason: 'Omar has nothing to share');
    expect(responses.single['u'], _sara.userId);
    expect(responses.single['to'], _laila.userId);
    expect(responses.single['rid'], request['rid']);
    expect(laila.document.remote, sara.document.unsaved);
    // The stroke Sara is drawing shows up too, from its first point.
    expect(
      laila.canvasSession.canvas.remoteActive.single.points,
      sara.canvasSession.canvas.activeStroke!.points,
    );
    expect(omar.document.remote, hasLength(1));
    sara.canvasSession.canvas.strokeEnd();
    await settle(tester);
    expect(laila.document.remote, sara.document.unsaved);
    await finish(tester);
  });

  testWidgets('drawing offline is sent after reconnecting', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    final channel = hub.channelOf(_sara.userId)..disconnect();
    await tester.pump();

    sara.draw(line);
    sara.draw([const Offset(100, 100), const Offset(130, 120)]);
    await settle(tester);
    expect(sara.document.unsaved, hasLength(2));
    expect(laila.document.remote, isEmpty);

    channel.connect();
    await settle(tester);
    expect(laila.document.remote, sara.document.unsaved);
    await finish(tester);
  });

  testWidgets('ignores strangers, other authors and its own echo', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.draw(line);
    laila.draw([const Offset(100, 100), const Offset(130, 120)]);
    await settle(tester);
    final saraStroke = sara.document.unsaved.single;
    final lailaStroke = laila.document.unsaved.single;

    // Someone who is not a member.
    hub.receiveMessage(
      _board,
      _stranger.userId,
      StrokesAddMessage([
        _pen([1, 1, 2, 2]),
      ]),
    );
    // Omar cannot take back Sara's stroke or claim Laila's as saved.
    hub
      ..receiveMessage(
        _board,
        _omar.userId,
        StrokeRemoveMessage([saraStroke.id]),
      )
      ..receiveMessage(
        _board,
        _omar.userId,
        StrokesSavedMessage({lailaStroke.id: 99}),
      )
      // Unknown version, and a message claiming to be from Laila herself.
      ..receive(_board, LiveEvent.strokesAdd, {
        'v': 2,
        'u': _omar.userId,
        's': [
          _pen([1, 1, 2, 2]).toJson(),
        ],
      })
      ..receiveMessage(
        _board,
        _laila.userId,
        StrokeRemoveMessage([lailaStroke.id]),
      );
    await settle(tester);

    expect(laila.document.remote, [saraStroke]);
    expect(laila.document.unsaved, [lailaStroke]);
    expect(laila.document.committed, isEmpty);
    expect(
      laila.stale,
      greaterThan(0),
      reason: 'an unknown sender: read members again',
    );
    await finish(tester);
  });

  testWidgets(
    'a member who joined later is heard once the members are read again',
    (tester) async {
      final laila = await join(tester, _laila, members: [_sara, _laila]);
      final omarStroke = _pen([1, 1, 2, 2]);
      hub.receiveMessage(_board, _omar.userId, StrokesAddMessage([omarStroke]));
      await settle(tester);
      expect(laila.document.remote, isEmpty);
      expect(laila.stale, 1);

      laila.live.updateMembers([_sara, _laila, _omar]);
      hub.receiveMessage(_board, _omar.userId, StrokesAddMessage([omarStroke]));
      await settle(tester);
      expect(laila.document.remote, [omarStroke.withPaintOrder(1)]);

      // Removed from the board: their strokes go.
      laila.live.updateMembers([_sara, _laila]);
      expect(laila.document.remote, isEmpty);
      await finish(tester);
    },
  );

  testWidgets('presence shows who is in; leaving drops their live strokes', (
    tester,
  ) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    expect(laila.live.onlineUserIds, {_sara.userId, _laila.userId});

    sara.draw(line);
    sara.draw([const Offset(100, 100), const Offset(130, 120)], lift: false);
    await settle(tester);
    expect(laila.document.remote, hasLength(1));
    expect(laila.live.cursors, hasLength(1));

    hub.channelOf(_sara.userId).disconnect();
    await settle(tester);
    expect(laila.live.onlineUserIds, {_laila.userId});
    expect(laila.document.remote, isEmpty);
    expect(laila.canvasSession.canvas.remoteActive, isEmpty);
    expect(laila.live.cursors, isEmpty);
    expect(
      laila.votes,
      greaterThan(0),
      reason: 'they may have taken a vote along',
    );

    // Back: their strokes come back with them.
    hub.channelOf(_sara.userId).connect();
    await settle(tester);
    expect(laila.live.onlineUserIds, {_sara.userId, _laila.userId});
    expect(laila.document.remote, sara.document.unsaved);
    expect(laila.canvasSession.canvas.remoteActive, hasLength(1));
    sara.canvasSession.canvas.strokeEnd();
    await finish(tester);
  });

  testWidgets('vote_changed asks to read the votes again', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.live.sendVoteChanged();
    await settle(tester);
    expect(laila.votes, 1);
    expect(sara.votes, 0);
    await finish(tester);
  });

  testWidgets('member_removed: the one it names checks their membership, the '
      'others read the members again', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    final omar = await join(tester, _omar);
    final stale = omar.stale;
    expect(laila.doubts, 0, reason: 'not for the first join');

    sara.live.sendMemberRemoved(_laila.userId);
    await settle(tester);
    expect([sara.doubts, laila.doubts, omar.doubts], [0, 1, 0]);
    expect(omar.stale, stale + 1);
    // A hint only: the session goes on until the server has answered.
    expect(laila.live.status, LiveStatus.connected);
    await finish(tester);
  });

  testWidgets('leaving on another device is noticed here', (tester) async {
    final sara = await join(tester, _sara);
    // Anything else from this user's other device is ignored.
    hub.receiveMessage(_board, _sara.userId, const VoteChangedMessage());
    await settle(tester);
    expect(sara.votes, 0);

    hub.receiveMessage(
      _board,
      _sara.userId,
      MemberRemovedMessage(_sara.userId),
    );
    await settle(tester);
    expect(sara.doubts, 1);
    await finish(tester);
  });

  testWidgets('membership is in doubt when the channel is lost and joined '
      'again', (tester) async {
    final sara = await join(tester, _sara);
    final channel = hub.channelOf(_sara.userId)..disconnect();
    expect(sara.doubts, 1);
    channel.connect();
    expect(sara.doubts, 2);
    await finish(tester);
  });

  testWidgets('a finished board stops the live session', (tester) async {
    final sara = await join(tester, _sara);
    final laila = await join(tester, _laila);
    sara.draw(line);
    await settle(tester);
    laila.canvasSession.finish();
    await laila.live.close();
    await settle(tester);
    expect(laila.live.status, LiveStatus.closed);
    expect(laila.document.remote, isEmpty);
    expect(hub.channelOf(_laila.userId).closed, isTrue);
    expect(sara.live.onlineUserIds, {_sara.userId});
    await finish(tester);
  });
}
