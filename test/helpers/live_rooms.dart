import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/drawing_document.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/canvas/rendering/canvas_painter.dart';
import 'package:doodle_rooms/features/canvas/rendering/ink_cache.dart';
import 'package:doodle_rooms/features/challenge/application/round_channel.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';
import 'package:fake_async/fake_async.dart';

import 'fake_strokes_repository.dart';
import 'fake_supabase_realtime.dart';
import 'live_1_3_1/board_live_session.dart' as old;
import 'live_1_3_1/device_1_3_1.dart';

const kLiveBoard = '0b7f5a52-9d3c-4d7e-8a51-2f4b8c9d1e60';

/// The members of [kLiveBoard]; a board has four at most.
final List<BoardMember> kLiveMembers = [
  for (var i = 1; i <= 4; i++)
    BoardMember(
      userId: 'user-$i',
      role: i == 1 ? BoardRole.admin : BoardRole.member,
      joinedAt: DateTime(2026),
      username: 'user_$i',
      displayName: 'M$i',
      avatarColor: AppColors.pink,
    ),
];

/// Free rooms of the same board on several devices, each with the app's own
/// live channel, over one [FakeRealtimeServer], in fake time.
class LiveRooms {
  LiveRooms(this.time);

  /// Runs [body] in fake time, and closes every room after it.
  static void run(void Function(LiveRooms rooms) body) => fakeAsync((time) {
    final rooms = LiveRooms(time);
    body(rooms);
    rooms.close();
  }, initialTime: DateTime(2026, 12, 24, 18));

  final FakeAsync time;
  final FakeRealtimeServer server = FakeRealtimeServer()
    ..members[kLiveBoard] = {for (final m in kLiveMembers) m.userId};
  final FakeStrokesRepository strokes = FakeStrokesRepository();
  final List<LiveRoom> open = [];

  /// Opens the room of member [number] (1 to 4); [is131] with the live code of
  /// version 1.3.1, which knows no paint order. With the [drafts] this device
  /// has. Over [channels] instead of the board's own channel when given.
  LiveRoom join(
    int number, {
    bool is131 = false,
    BoardChannelFactory? channels,
    MemoryDraftStore? drafts,
  }) {
    final me = kLiveMembers[number - 1];
    final server = is131 ? Strokes131(strokes) : strokes;
    final session = BoardCanvasSession(
      boardId: kLiveBoard,
      userId: me.userId,
      strokes: server,
      drafts: drafts ?? MemoryDraftStore(),
    )..load();
    session.canvas.setViewportSize(const Size(540, 720));
    final random = math.Random(number);
    final LiveRoom room;
    if (is131) {
      final live = old.BoardLiveSession(
        boardId: kLiveBoard,
        me: me,
        members: kLiveMembers,
        canvasSession: session,
        strokes: server,
        channels: ({required boardId, required userId}) =>
            Channel131(this.server.channels(boardId: boardId, userId: userId)),
        random: random,
      );
      room = LiveRoom._(this, me.userId, session, null, live.dispose);
    } else {
      final live = BoardLiveSession(
        boardId: kLiveBoard,
        me: me,
        members: kLiveMembers,
        canvasSession: session,
        strokes: strokes,
        channels: channels ?? this.server.channels,
        random: random,
      );
      room = LiveRoom._(this, me.userId, session, live, live.dispose);
    }
    open.add(room);
    wait(1);
    return room;
  }

  /// Lets [seconds] pass.
  void wait(double seconds) =>
      time.elapse(Duration(microseconds: (seconds * 1e6).round()));

  void close() {
    for (final room in List.of(open)) {
      room.leave();
    }
    wait(60);
  }
}

class LiveRoom {
  LiveRoom._(
    this._rooms,
    this.userId,
    this.canvasSession,
    this._live,
    this._disposeLive,
  );

  final LiveRooms _rooms;
  final String userId;
  final BoardCanvasSession canvasSession;
  final BoardLiveSession? _live;
  final void Function() _disposeLive;

  bool get is131 => _live == null;
  BoardLiveSession get live => _live!;
  FakeRealtimeClient get client => _rooms.server.client(userId);
  CanvasController get canvas => canvasSession.canvas;
  DrawingDocument get document => canvas.document;

  /// All finished strokes, in the order they are painted.
  List<Stroke> get painted => document.strokes;

  /// Finished strokes drawn here and not saved.
  List<Stroke> get mine => document.unsaved;

  /// Finished strokes of [other] that are here, in the order they are painted.
  List<Stroke> of(LiveRoom other) => [
    for (final s in document.pending)
      if (document.remoteAuthorOf(s.id) == other.userId) s,
  ];

  /// Points of the strokes the others are drawing now.
  List<int> get livePoints => [
    for (final s in canvas.remoteActive) s.points.length ~/ 2,
  ];

  final InkCache _ink = InkCache();
  late final CanvasPainter _painter = CanvasPainter(
    controller: canvas,
    cache: _ink,
    devicePixelRatio: 1,
  );

  /// How many strokes the screen of this device has painted so far.
  int get paintedStrokes => _ink.paintedStrokes;

  /// What this device shows, once it is done painting. The same ink is kept
  /// from one time to the next, as on a phone.
  Image screenshot() {
    final size = canvas.viewport.size;
    do {
      _painter.paint(Canvas(PictureRecorder()), size);
    } while (_ink.isBusy);
    final recorder = PictureRecorder();
    _painter.paint(Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(size.width.ceil(), size.height.ceil());
    picture.dispose();
    return image;
  }

  void leave() {
    if (!_rooms.open.remove(this)) return;
    _ink.dispose();
    _disposeLive();
    canvasSession.dispose();
  }

  /// Draws a whole stroke of [points] points, 120 a second, from [from] on.
  void draw({
    int points = 60,
    Offset from = const Offset(60, 60),
    bool lift = true,
  }) {
    canvas.strokeStart(from);
    move(points - 1, from: from);
    if (lift) canvas.strokeEnd();
  }

  /// Moves the finger that is down on along the same wave.
  void move(int points, {Offset from = const Offset(60, 60), int start = 1}) {
    for (var i = start; i < start + points; i++) {
      _rooms.time.elapse(const Duration(microseconds: 8333));
      canvas.strokeUpdate(
        from + Offset(i * 2 % 400, 60 * math.sin(i / 9) + i ~/ 200 * 12),
      );
    }
  }
}

/// A member who draws all the time, like someone who fills a page: strokes of
/// a fraction of a second up to a few, short pauses, and now and then another
/// tool or brush. The touch screen reports 120 points a second.
class BusyPen {
  BusyPen(
    this.room,
    int seed, {
    this.longStrokes = false,
    this.undoShare = 0,
    this.redoShare = 0,
    this.brushes = true,
    this.shapes = false,
  }) : _random = math.Random(seed) {
    _next(_random.nextInt(300));
  }

  final LiveRoom room;
  final bool longStrokes;
  final double undoShare;
  final double redoShare;
  final bool brushes;

  /// Draws one of the shapes every other time.
  final bool shapes;
  final math.Random _random;
  Timer? _timer;
  int _left = 0;
  Offset _at = Offset.zero;
  double _angle = 0;

  int strokes = 0;

  /// When it took a stroke back last.
  DateTime? undoneAt;

  void _next(int pause) =>
      _timer = Timer(Duration(milliseconds: pause), _start);

  void _start() {
    final canvas = room.canvas;
    if (_random.nextDouble() < undoShare) {
      canvas.undo();
      undoneAt = clock.now();
    }
    if (redoShare > 0 && _random.nextDouble() < redoShare) {
      undoneAt = clock.now();
      canvas.undo();
      canvas.undo();
      canvas.redo();
    }
    switch (_random.nextInt(brushes ? 6 : 3)) {
      case 0:
        canvas.setTool(StrokeTool.marker);
      case 1:
        canvas.setTool(StrokeTool.eraser);
      case 2:
        canvas.setBrush(null);
      default:
        final all = StrokeBrush.values;
        canvas.setBrush(all[_random.nextInt(all.length)].id);
    }
    if (shapes) {
      final all = CanvasShape.values;
      final isShape = canvas.tool != StrokeTool.eraser && _random.nextBool();
      if (canvas.tool != StrokeTool.eraser) {
        canvas.setShape(isShape ? all[_random.nextInt(all.length)] : null);
      }
    }
    _left = longStrokes
        ? 600 + _random.nextInt(600)
        : 5 + _random.nextInt(_random.nextBool() ? 60 : 300);
    _at = Offset(
      60 + _random.nextDouble() * 400,
      60 + _random.nextDouble() * 600,
    );
    canvas.strokeStart(_at);
    strokes++;
    _timer = Timer.periodic(const Duration(microseconds: 8333), (_) => _move());
  }

  void _move() {
    _angle += _random.nextDouble() - 0.5;
    final next = _at + Offset.fromDirection(_angle, 3);
    if (const Rect.fromLTRB(20, 20, 520, 700).contains(next)) {
      _at = next;
      room.canvas.strokeUpdate(_at);
    } else {
      _angle += 2;
    }
    if (--_left > 0) return;
    room.canvas.strokeEnd();
    _timer?.cancel();
    _next(60 + _random.nextInt(400));
  }

  /// Lifts the finger for good.
  void stop() {
    _timer?.cancel();
    if (room.canvas.activeStroke != null) room.canvas.strokeEnd();
  }
}

/// Now, in the fake time of the rooms.
DateTime get liveNow => clock.now();

/// The canvas of a challenge round on the board's channel, as the challenge
/// session sets it up.
class RoundOnly implements BoardChannel {
  RoundOnly(this._parent, String roundId) : _round = _parent.round(roundId);

  final ChallengeChannel _parent;
  final BoardChannel _round;

  @override
  LiveDiagnostics? get diagnostics => _round.diagnostics;

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    _round.join(handlers, presence);
    _parent.join(
      BoardChannelHandlers(
        onStatus: (_) {},
        onBroadcast: (_, _) {},
        onPresence: (_) {},
      ),
      presence,
    );
  }

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) =>
      _round.send(event, payload);

  @override
  Future<void> setTracked(bool tracked) => _parent.setTracked(tracked);

  @override
  Future<void> close() => _parent.close();
}
