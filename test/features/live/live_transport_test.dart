import 'dart:math' as math;
import 'dart:ui';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/application/challenge_session.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/application/scrapbook_session.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/fake_supabase_realtime.dart';

/// Two members on the app's real live channel ([SupabaseBoardChannel]),
/// over a Realtime that behaves like Supabase's: private channels, no echo
/// to the sender, lost connections, closed channels and expired tokens.
///
/// "Live" means the other member sees a stroke while it is drawn, from
/// `stroke_begin` and `stroke_points`, not only once it ends.
const _board = '0b7f5a52-9d3c-4d7e-8a51-2f4b8c9d1e60';
const _topic = 'board:$_board';

BoardMember _member(String id, String name, {bool admin = false}) =>
    BoardMember(
      userId: id,
      role: admin ? BoardRole.admin : BoardRole.member,
      joinedAt: DateTime(2026),
      username: id.replaceAll('-', '_'),
      displayName: name,
      avatarColor: AppColors.pink,
    );

final _sara = _member('user-1', 'سارة', admin: true);
final _laila = _member('user-2', 'ليلى');
final _members = [_sara, _laila];

const _strokeEvents = {
  LiveEvent.strokeBegin,
  LiveEvent.strokePoints,
  LiveEvent.strokeEnd,
  LiveEvent.strokeRemove,
  LiveEvent.strokesSaved,
  LiveEvent.strokesAdd,
  LiveEvent.strokesRequest,
  LiveEvent.syncResponse,
  LiveEvent.cursor,
};

/// One member's free room (or the drawing layer of a scrapbook).
class _Room {
  _Room(this.canvasSession, this.live, [this.scrapbook]);

  final BoardCanvasSession canvasSession;
  final BoardLiveSession live;
  final ScrapbookSession? scrapbook;

  CanvasController get canvas => canvasSession.canvas;

  /// Points (x and y) of the other members' strokes being drawn.
  List<int> get liveLengths => [
    for (final s in canvas.remoteActive) s.points.length,
  ];

  Set<String> get remoteIds => {for (final s in canvas.document.remote) s.id};

  void dispose() {
    scrapbook?.dispose();
    live.dispose();
    canvasSession.dispose();
  }
}

void main() {
  late FakeAsync time;
  late FakeRealtimeServer realtime;
  late FakeStrokesRepository strokes;
  late FakeItemsServer items;

  void run(void Function() body) => fakeAsync((async) {
    time = async;
    realtime = FakeRealtimeServer()
      ..members[_board] = {for (final m in _members) m.userId};
    strokes = FakeStrokesRepository();
    items = FakeItemsServer();
    body();
  });

  _Room open(BoardMember me, {bool scrapbook = false}) {
    final canvasSession = BoardCanvasSession(
      boardId: _board,
      userId: me.userId,
      strokes: strokes,
      drafts: MemoryDraftStore(),
    )..load();
    canvasSession.canvas.setViewportSize(const Size(270, 360));
    final book = scrapbook
        ? (ScrapbookSession(
            boardId: _board,
            userId: me.userId,
            repository: items.as(me.userId),
            media: FakeMediaRepository(),
            cache: MemoryMediaCache(),
          )..updateMembers(_members))
        : null;
    final live = BoardLiveSession(
      boardId: _board,
      me: me,
      members: _members,
      canvasSession: canvasSession,
      strokes: strokes,
      channels: realtime.channels,
      items: book,
      random: math.Random(1),
    );
    book
      ?..attachLive(live)
      ..load();
    time.elapse(const Duration(seconds: 1));
    return _Room(canvasSession, live, book);
  }

  /// Starts a stroke on [room] and moves the pen [steps] times.
  void penDown(_Room room, {int steps = 3}) {
    room.canvas.strokeStart(const Offset(20, 20));
    for (var i = 1; i <= steps; i++) {
      room.canvas.strokeUpdate(Offset(20.0 + i * 15, 20.0 + i * 10));
    }
  }

  void more(_Room room, {int from = 4, int steps = 3}) {
    for (var i = from; i < from + steps; i++) {
      room.canvas.strokeUpdate(Offset(20.0 + i * 15, 20.0 + i * 10));
    }
  }

  /// Draws on [from] and checks [to] sees the stroke grow, then end.
  /// Right after a reconnection, or with other news to send first, messages
  /// take longer: [within] is for each step.
  void expectLiveStroke(
    _Room from,
    _Room to, {
    Duration within = const Duration(milliseconds: 300),
  }) {
    final before = to.remoteIds;
    penDown(from);
    time.elapse(within);
    expect(to.liveLengths, hasLength(1), reason: 'seen while drawn');
    final first = to.liveLengths.single;
    expect(first, greaterThanOrEqualTo(4));

    more(from);
    time.elapse(within);
    expect(to.liveLengths.single, greaterThan(first), reason: 'it grows');

    from.canvas.strokeEnd();
    time.elapse(within);
    expect(to.liveLengths, isEmpty);
    expect(to.remoteIds.difference(before), isNotEmpty, reason: 'finished');
  }

  group('a free room', () {
    test('the other member sees a stroke grow while it is drawn', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        expect(sara.live.status, LiveStatus.connected);
        expect(laila.live.status, LiveStatus.connected);

        expectLiveStroke(sara, laila);
        expectLiveStroke(laila, sara);
        // Over the wire, as it is drawn: begin and points before the end.
        final sent = realtime.eventsFrom('user-1', topic: _topic);
        expect(
          sent.indexOf(LiveEvent.strokeBegin),
          lessThan(sent.indexOf(LiveEvent.strokePoints)),
        );
        expect(
          sent.indexOf(LiveEvent.strokePoints),
          lessThan(sent.indexOf(LiveEvent.strokeEnd)),
        );
        // Never to the sender itself.
        expect(sara.liveLengths, isEmpty);
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('presence shows who is in the room, and who left it', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        expect(sara.live.onlineUserIds, {'user-1', 'user-2'});
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
        expect(sara.live.onlineUserIds, {'user-1'});
        sara.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('in the background, this user is away but still connected', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        expect(laila.live.onlineUserIds, {'user-1', 'user-2'});
        sara.live.setAway(true);
        time.elapse(const Duration(milliseconds: 100));
        expect(laila.live.onlineUserIds, {'user-2'});
        expect(sara.live.status, LiveStatus.connected);
        // Still gets what is drawn while away.
        expectLiveStroke(
          laila,
          sara,
          within: const Duration(milliseconds: 600),
        );
        sara.live.setAway(false);
        time.elapse(const Duration(milliseconds: 100));
        expect(laila.live.onlineUserIds, {'user-1', 'user-2'});
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('the diagnostics count joins, events and errors', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        expectLiveStroke(sara, laila);
        final mine = realtime.diagnosticsOf('user-1');
        final theirs = realtime.diagnosticsOf('user-2');
        expect(mine.state, ChannelState.joined);
        expect(mine.joins, 1);
        expect(mine.sent[LiveEvent.strokeBegin], 1);
        expect(mine.sent[LiveEvent.strokePoints], greaterThan(0));
        expect(theirs.received[LiveEvent.strokeBegin], 1);
        expect(theirs.received[LiveEvent.strokeEnd], 1);
        expect(theirs.unreadable, 0);
        expect(theirs.lastReceivedAt, isNotNull);
        expect(mine.present, {'user-1', 'user-2'});

        realtime.client('user-1').expireToken();
        time.elapse(const Duration(seconds: 5));
        expect(mine.state, ChannelState.joined);
        expect(mine.joins, 2);
        expect(mine.reopens, 1);
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
        expect(mine.state, ChannelState.left);
      });
    });

    test('a lost connection comes back and strokes flow again', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        realtime
            .client('user-1')
            .dropConnection(back: const Duration(seconds: 3));
        time.elapse(const Duration(milliseconds: 100));
        expect(sara.live.status, LiveStatus.reconnecting);
        time.elapse(const Duration(seconds: 5));
        expect(sara.live.status, LiveStatus.connected);
        expectLiveStroke(
          sara,
          laila,
          within: const Duration(milliseconds: 700),
        );
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('a channel the server closes (expired token) is joined again with '
        'a fresh token', () {
      run(() {
        final sara = open(_sara);
        final laila = open(_laila);
        final client = realtime.client('user-1');
        final refreshes = client.authRefreshes;
        client.expireToken();
        time.elapse(const Duration(milliseconds: 100));
        expect(sara.live.status, LiveStatus.reconnecting);
        time.elapse(const Duration(seconds: 30));
        expect(sara.live.status, LiveStatus.connected);
        expect(client.authRefreshes, greaterThan(refreshes));
        // One channel on the topic, never two.
        expect(client.links, hasLength(1));
        expectLiveStroke(sara, laila);
        expectLiveStroke(laila, sara);
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('a refused join is tried again (joined before the policies knew)', () {
      run(() {
        realtime.members[_board] = {'user-1'};
        final sara = open(_sara);
        final laila = open(_laila);
        expect(laila.live.status, isNot(LiveStatus.connected));
        realtime.members[_board]!.add('user-2');
        time.elapse(const Duration(seconds: 30));
        expect(laila.live.status, LiveStatus.connected);
        expectLiveStroke(sara, laila);
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('messages from an older app (not nested) are still understood', () {
      run(() {
        final laila = open(_laila);
        final link = realtime.client('user-1').open(_topic, presenceKey: 'u');
        link.subscribe((_, _) {});
        time.elapse(const Duration(milliseconds: 10));
        // What 1.3.0 sends: the live payload itself.
        link.broadcast(
          LiveEvent.strokeBegin,
          LiveEnvelope(
            'user-1',
            const StrokeBeginMessage(
              id: '7d1f0c64-3b0e-4d36-9b8f-0c6f4f6f2a11',
              tool: StrokeTool.pen,
              color: Color(0xFF1E1E24),
              width: 8,
            ),
          ).toPayload(),
        );
        link.broadcast(
          LiveEvent.strokePoints,
          LiveEnvelope(
            'user-1',
            const StrokePointsMessage(
              id: '7d1f0c64-3b0e-4d36-9b8f-0c6f4f6f2a11',
              index: 0,
              points: [10, 10, 30, 40],
            ),
          ).toPayload(),
        );
        // The points are shown bit by bit.
        time.elapse(const Duration(milliseconds: 200));
        expect(laila.liveLengths, [4]);
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });
  });

  group('a scrapbook', () {
    test('the drawing layer is live, next to the photos and notes', () {
      run(() {
        final sara = open(_sara, scrapbook: true);
        final laila = open(_laila, scrapbook: true);
        expectLiveStroke(sara, laila);
        expectLiveStroke(laila, sara);

        sara.scrapbook!.addNote(
          const NoteContent(text: 'مرحبا', color: AppColors.ink),
          center: const Offset(200, 200),
        );
        time.elapse(const Duration(seconds: 1));
        expect(laila.scrapbook!.items, hasLength(1));
        sara.dispose();
        laila.dispose();
        time.elapse(const Duration(seconds: 1));
      });
    });
  });

  group('a challenge', () {
    late FakeChallengeServer server;
    late List<ChallengeSession> sessions;

    void openChallenge(ChallengeOptions options) {
      server = FakeChallengeServer();
      server.addBoard(
        _board,
        members: () => {for (final m in _members) m.userId},
        admins: () => {'user-1'},
        options: options,
      );
      sessions = [
        for (final m in _members)
          ChallengeSession(
            boardId: _board,
            userId: m.userId,
            members: _members,
            repository: server.as(m.userId),
            drafts: MemoryDraftStore(),
            channels: realtime.channels,
            random: math.Random(m.userId.hashCode),
          ),
      ];
      time.elapse(const Duration(seconds: 1));
      sessions.first.start();
      time.elapse(const Duration(seconds: 1));
      for (final s in sessions) {
        expect(s.round!.phase, ChallengePhase.drawing);
        s.canvas!.canvas.setViewportSize(const Size(270, 360));
      }
      time.elapse(const Duration(seconds: 1));
    }

    void closeChallenge() {
      for (final s in sessions) {
        s.dispose();
      }
      time.elapse(const Duration(seconds: 1));
    }

    _Room roomOf(ChallengeSession s) => _Room(s.canvas!, s.live!);

    test('a team round is live for the team while it is drawn', () {
      fakeAsync((async) {
        time = async;
        realtime = FakeRealtimeServer()
          ..members[_board] = {for (final m in _members) m.userId};
        async.elapse(const Duration(seconds: 1));
        openChallenge(const ChallengeOptions(minutes: 5));
        final [sara, laila] = [for (final s in sessions) roomOf(s)];
        expect(sessions.first.live!.status, LiveStatus.connected);
        expectLiveStroke(sara, laila);
        expectLiveStroke(laila, sara);
        closeChallenge();
      }, initialTime: DateTime(2026, 12, 21, 18));
    });

    test('a versus round sends no stroke to anyone while it is drawn', () {
      fakeAsync((async) {
        time = async;
        realtime = FakeRealtimeServer()
          ..members[_board] = {for (final m in _members) m.userId};
        async.elapse(const Duration(seconds: 1));
        openChallenge(
          const ChallengeOptions(mode: ChallengeMode.versus, minutes: 5),
        );
        final [sara, laila] = sessions;
        expect(sara.live, isNull);
        final canvas = sara.canvas!.canvas
          ..strokeStart(const Offset(20, 20))
          ..strokeUpdate(const Offset(40, 50))
          ..strokeUpdate(const Offset(60, 40));
        async.elapse(const Duration(milliseconds: 200));
        canvas.strokeEnd();
        async.elapse(const Duration(seconds: 3));

        final sent = realtime.eventsFrom('user-1', topic: _topic).toSet();
        expect(sent.intersection(_strokeEvents), isEmpty);
        // Only that this member is drawing.
        expect(sent, contains(LiveEvent.drawingPresence));
        expect(laila.drawingIds.value, {'user-1'});
        expect(laila.canvas!.canvas.remoteActive, isEmpty);
        expect(laila.canvas!.canvas.document.remote, isEmpty);
        closeChallenge();
      }, initialTime: DateTime(2026, 12, 21, 18));
    });
  });
}
