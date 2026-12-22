import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/application/board_canvas_session.dart';
import '../../canvas/application/canvas_controller.dart';
import '../../canvas/data/strokes_repository.dart';
import '../../canvas/domain/drawing_document.dart';
import '../../canvas/domain/stroke.dart';
import '../data/board_channel.dart';
import '../domain/live_protocol.dart';
import '../domain/live_stroke_book.dart';

enum LiveStatus {
  /// Joining the channel for the first time.
  connecting,

  /// Joined: strokes, cursors and presence flow both ways.
  connected,

  /// The connection dropped and the channel is joining again. Drawing
  /// goes on; what was drawn meanwhile is sent after rejoining.
  reconnecting,

  /// Closed for good (the room closed, or the board finished).
  closed,
}

/// Another member's pen while they draw.
class LiveCursor {
  LiveCursor({required this.userId, required this.position});

  final String userId;

  /// In logical canvas units.
  Offset position;

  /// False once the pen has not moved for [BoardLiveSession.cursorFade];
  /// the cursor then fades out.
  bool visible = true;

  Timer? _fade;
  Timer? _drop;
}

/// The scrapbook side of a live board. The session only carries its messages.
abstract interface class LiveItemsListener {
  /// The channel was joined (again): things may have been missed.
  void liveJoined();

  /// [sender], a current member, joined and does not know who holds what.
  void liveSyncRequested(String sender);

  void liveItemMessage(String sender, LiveItemMessage message);

  /// These members left the room or the board.
  void liveMembersLeft(Set<String> userIds);
}

/// What a board's room needs from its live side, whatever the type of the
/// board.
abstract interface class RoomLive implements Listenable {
  String get userId;
  LiveStatus get status;

  /// Members in the room right now, this user included.
  Set<String> get onlineUserIds;

  /// The current members (after the room was read again).
  void updateMembers(List<BoardMember> members);

  /// Announces that the votes to finish the board changed.
  void sendVoteChanged();

  /// Announces that [memberId] was removed, or left (this user).
  void sendMemberRemoved(String memberId);

  /// The app went to the background ([away]) or came back: the others see
  /// this user leave the room and come back.
  void setAway(bool away);
}

class _Signal extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Most remote strokes kept for the whole board (the board limit).
const int _kMaxRemoteStrokes = 20000;

/// The live side of a board room: streams this device's strokes to the
/// other members and shows theirs, tracks who is in the room, and keeps
/// the committed strokes complete across reconnections.
///
/// Protocol (see `live_protocol.dart`), on one private channel per board:
///
/// - While drawing: `stroke_begin`, then `stroke_points` batches every
///   [pointsInterval] with the new points only, then `stroke_end` with the
///   point count. Receivers prepare the finished stroke from those points
///   exactly as the sender does (same simplification), so it looks the
///   same before and after saving. `cursor` follows the pen every
///   [cursorInterval].
/// - Unsaved strokes are kept in step by comparing this device's unsaved
///   strokes with what the others were told: `stroke_remove` for undo and
///   discard, `strokes_saved` (id and seq) after saving, `strokes_add`
///   (whole strokes) after a redo or a restored draft.
/// - On every join: `sync_request`; every member with unsaved strokes
///   answers once, after a random delay so they do not all answer at the
///   same moment, with `sync_response`. The joiner also sends all of its
///   own unsaved strokes again, and the stroke it is drawing from its
///   first point.
/// - Gap repair on every join: committed strokes after the last seq read
///   from the server are fetched again. Everything is keyed by stroke id,
///   so duplicates from any path are ignored.
///
/// - `member_removed` after someone was removed or left. Receivers read the
///   members again; the one it names asks the server whether they are still
///   a member ([onMembershipDoubt]).
///
/// - `item_upsert`, `item_remove`, `item_lock` and `item_unlock` are about the
///   items of a scrapbook. They are passed on to [items] (see
///   `ScrapbookSession`).
///
/// Realtime checks the policies when joining and when it gets a new JWT, not
/// for every message, so someone removed could stay connected. Besides the
/// message above, membership is therefore checked again whenever the channel
/// is lost, refused or joined again.
///
/// Messages that do not decode, have another version, break the limits, or
/// come from someone who is not a current member are ignored.
class BoardLiveSession extends ChangeNotifier
    implements LocalStrokeListener, RoomLive {
  BoardLiveSession({
    required this.boardId,
    required this.me,
    required List<BoardMember> members,
    required this.canvasSession,
    required this._strokes,
    required this._channels,
    this.onVotesChanged,
    this.onMembersStale,
    this.onMembershipDoubt,
    this.items,
    this.pointsInterval = const Duration(milliseconds: 50),
    this.cursorInterval = const Duration(milliseconds: 100),
    this.cursorFade = const Duration(milliseconds: 1500),
    this.syncDelay = (
      const Duration(milliseconds: 50),
      const Duration(milliseconds: 400),
    ),
    this.repairRetryDelay = const Duration(seconds: 3),
    this.presenceGrace = const Duration(seconds: 10),
    math.Random? random,
    String Function()? newRequestId,
  }) : _random = random ?? math.Random(),
       _newRequestId = newRequestId ?? const Uuid().v4 {
    _setMembers(members);
    canvas
      ..strokeListener = this
      ..addListener(_onCanvasChanged);
    _seenUnsavedRevision = document.unsavedRevision;
    canvasSession.addListener(_onCanvasSessionChanged);
    _onCanvasSessionChanged();
  }

  final String boardId;

  /// The signed-in user as a member of this board.
  final BoardMember me;

  final BoardCanvasSession canvasSession;
  final StrokesRepository _strokes;
  final BoardChannelFactory _channels;

  /// Finish votes or the board status changed somewhere: read them again.
  final VoidCallback? onVotesChanged;

  /// The member list looks out of date (someone unknown is here, or
  /// someone left): read it again and pass it to [updateMembers].
  final VoidCallback? onMembersStale;

  /// This user may not be a member any more: ask the server.
  final VoidCallback? onMembershipDoubt;

  /// The board's items; null when it is not a scrapbook.
  final LiveItemsListener? items;

  final Duration pointsInterval;
  final Duration cursorInterval;
  final Duration cursorFade;

  /// Shortest and longest wait before answering a `sync_request`.
  final (Duration, Duration) syncDelay;
  final Duration repairRetryDelay;

  /// How long the others are still shown in the room after this device
  /// lost the channel; after that nobody knows, and they are shown away.
  final Duration presenceGrace;

  final math.Random _random;
  final String Function() _newRequestId;

  CanvasController get canvas => canvasSession.canvas;
  DrawingDocument get document => canvas.document;
  @override
  String get userId => me.userId;

  LiveStatus _status = LiveStatus.connecting;
  @override
  LiveStatus get status => _status;
  bool get isConnected => _status == LiveStatus.connected;

  Map<String, BoardMember> _members = {};
  Set<String> _present = {};

  /// Members in the room right now: this user, and the others as last
  /// seen (kept for [presenceGrace] while reconnecting).
  @override
  Set<String> get onlineUserIds => {
    for (final id in _present)
      if (_members.containsKey(id)) id,
    userId,
  };

  final LiveStrokeBook _book = LiveStrokeBook();

  final Map<String, LiveCursor> _cursors = {};
  final _Signal _cursorSignal = _Signal();

  /// Fires when [cursors] change (often; kept apart from the rest).
  Listenable get cursorChanges => _cursorSignal;

  /// Pens of members drawing now, and fading ones.
  List<LiveCursor> get cursors => List.unmodifiable(_cursors.values);

  /// The member a cursor belongs to.
  BoardMember? memberOf(String userId) => _members[userId];

  BoardChannel? _channel;
  bool _closed = false;

  /// The board finished: see [finish].
  bool _finished = false;
  bool _joinedBefore = false;
  Timer? _presenceLost;

  /// Highest seq up to which every committed stroke has been read from the
  /// server. Not moved by broadcasts: a stroke saved by someone whose
  /// message never arrived still has a lower seq than one that did.
  int _syncedSeq = 0;
  bool _repairing = false;
  bool _repairAgain = false;
  Timer? _repairRetry;

  /// Unsaved strokes of this device the others were told about.
  Set<String> _announced = {};
  late int _seenUnsavedRevision;

  /// The stroke being drawn here, and how many of its points were sent on
  /// the current connection (null: its begin was not sent on it).
  ActiveStroke? _active;
  int? _activeSent;
  Timer? _pointsTimer;
  Timer? _cursorTimer;

  /// Requests already answered (or being answered), newest last.
  final List<String> _answered = [];
  final List<Timer> _syncTimers = [];

  /// Sync requests from senders not (yet) known as members.
  final List<(String, String)> _waitingRequests = [];

  // --- Lifecycle -----------------------------------------------------------

  void _onCanvasSessionChanged() {
    if (_closed || _channel != null) return;
    if (canvasSession.loadState != CanvasLoadState.ready) return;
    if (canvasSession.readOnly && !_finished) return;
    _syncedSeq = document.lastSeq;
    final channel = _channels(boardId: boardId, userId: userId);
    _channel = channel;
    channel.join(
      BoardChannelHandlers(
        onStatus: _onStatus,
        onBroadcast: _onBroadcast,
        onPresence: _onPresence,
      ),
      {
        'user_id': userId,
        'display_name': me.displayName,
        'avatar_color': colorToHex(me.avatarColor),
      },
    );
  }

  /// The board finished while the room is open. The members are still in
  /// the room together, so the channel stays joined and presence goes on;
  /// only the drawing is over. What the others had not saved is dropped, as
  /// nobody can save it any more.
  void finish() {
    if (_closed || _finished) return;
    _finished = true;
    _stopDrawing();
    // Saved by the others at the last moment.
    if (isConnected) unawaited(_repair());
    // The canvas may still have been loading.
    _onCanvasSessionChanged();
    notifyListeners();
  }

  /// Leaves the channel and drops everything remote. Also done by
  /// [dispose].
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _status = LiveStatus.closed;
    _presenceLost?.cancel();
    _repairRetry?.cancel();
    canvasSession.removeListener(_onCanvasSessionChanged);
    _stopDrawing();
    final channel = _channel;
    _channel = null;
    notifyListeners();
    await channel?.close();
  }

  /// Nothing drawn here is sent any more, and nothing the others are
  /// drawing is shown.
  void _stopDrawing() {
    _pointsTimer?.cancel();
    _pointsTimer = null;
    _cursorTimer?.cancel();
    _cursorTimer = null;
    _active = null;
    _activeSent = null;
    for (final timer in _syncTimers) {
      timer.cancel();
    }
    _syncTimers.clear();
    _waitingRequests.clear();
    for (final cursor in _cursors.values) {
      cursor._fade?.cancel();
      cursor._drop?.cancel();
    }
    _cursors.clear();
    canvas.removeListener(_onCanvasChanged);
    if (identical(canvas.strokeListener, this)) canvas.strokeListener = null;
    _book.clear();
    canvas.setRemoteActive(const []);
    if (document.remoteCount > 0) {
      document.clearRemote();
      canvas.documentChanged();
    }
  }

  @override
  void dispose() {
    unawaited(close());
    _cursorSignal.dispose();
    super.dispose();
  }

  // --- Members -------------------------------------------------------------

  @override
  void updateMembers(List<BoardMember> members) {
    if (_closed) return;
    final before = _members.keys.toSet();
    _setMembers(members);
    final ids = _members.keys.toSet();
    final gone = before.difference(ids);
    if (gone.isNotEmpty) items?.liveMembersLeft(gone);
    var changed = _book.retainAuthors(ids);
    if (changed) _publishRemoteActive();
    final goneAuthors = {
      for (final s in document.remote) document.remoteAuthorOf(s.id)!,
    }.where((id) => !ids.contains(id));
    for (final id in goneAuthors.toList()) {
      changed = document.removeRemoteOf(id) > 0 || changed;
    }
    if (changed) canvas.documentChanged();
    _cursors.keys
        .where((id) => !ids.contains(id))
        .toList()
        .forEach(_dropCursor);

    final waiting = List.of(_waitingRequests);
    _waitingRequests.clear();
    for (final (sender, rid) in waiting) {
      if (_members.containsKey(sender)) _answer(sender, rid);
    }
    notifyListeners();
  }

  void _setMembers(List<BoardMember> members) {
    _members = {for (final m in members) m.userId: m};
  }

  bool _staleRequested = false;

  void _membersStale() {
    // Once until the next update, so a burst of messages asks once.
    if (_staleRequested) return;
    _staleRequested = true;
    scheduleMicrotask(() => _staleRequested = false);
    onMembersStale?.call();
  }

  // --- Connection ----------------------------------------------------------

  void _onStatus(bool joined) {
    if (_closed) return;
    if (!joined || _joinedBefore) onMembershipDoubt?.call();
    if (joined) {
      _joinedBefore = true;
      _status = LiveStatus.connected;
      _presenceLost?.cancel();
      _presenceLost = null;
      _onJoined();
    } else {
      _status = LiveStatus.reconnecting;
      _presenceLost ??= Timer(presenceGrace, _forgetPresence);
      // The stroke being drawn starts over on the next connection.
      _activeSent = null;
      _pointsTimer?.cancel();
      _pointsTimer = null;
    }
    notifyListeners();
  }

  /// Lost for a while: who is in the room is not known any more.
  void _forgetPresence() {
    _presenceLost = null;
    if (_closed || isConnected || _present.isEmpty) return;
    _present = {};
    notifyListeners();
  }

  @override
  void setAway(bool away) {
    if (_closed) return;
    unawaited(_channel?.setTracked(!away));
  }

  void _onJoined() {
    if (_finished) {
      unawaited(_repair());
      return;
    }
    _send(SyncRequestMessage(_newRequestId()));
    _syncOwnStrokes(resendAll: true);
    final active = _active;
    if (active != null) {
      _sendBegin(active);
      _flushPoints();
    }
    unawaited(_repair());
    items?.liveJoined();
  }

  /// Fetches committed strokes saved after [_syncedSeq]: what this device
  /// may have missed while it was away. Duplicates are ignored by id.
  Future<void> _repair() async {
    if (_repairing) {
      _repairAgain = true;
      return;
    }
    _repairing = true;
    _repairRetry?.cancel();
    try {
      do {
        _repairAgain = false;
        while (true) {
          final page = await _strokes.fetchStrokes(
            boardId,
            afterSeq: _syncedSeq,
          );
          if (_closed) return;
          if (page.isNotEmpty) {
            _syncedSeq = math.max(_syncedSeq, page.last.seq!);
            if (document.addCommitted(page) > 0) canvas.documentChanged();
          }
          if (page.length < kStrokesPageSize) break;
        }
      } while (_repairAgain && !_closed);
    } on BoardFailureException {
      if (!_closed && isConnected) {
        _repairRetry = Timer(repairRetryDelay, () => unawaited(_repair()));
      }
    } finally {
      _repairing = false;
    }
  }

  // --- Sending -------------------------------------------------------------

  void _send(LiveMessage message) {
    final channel = _channel;
    if (channel == null || !isConnected) return;
    final envelope = LiveEnvelope(userId, message);
    unawaited(channel.send(envelope.event, envelope.toPayload()));
  }

  /// Sends a message about a scrapbook item. False when it was dropped
  /// because the channel is not connected.
  bool sendItem(LiveItemMessage message) {
    if (_channel == null || !isConnected) return false;
    _send(message);
    return true;
  }

  void _sendStrokes(List<Stroke> strokes) {
    for (final batch in strokeMessageBatches(strokes)) {
      _send(StrokesAddMessage(batch));
    }
  }

  @override
  void sendVoteChanged() => _send(const VoteChangedMessage());

  @override
  void sendMemberRemoved(String memberId) =>
      _send(MemberRemovedMessage(memberId));

  void _onCanvasChanged() {
    final revision = document.unsavedRevision;
    if (revision == _seenUnsavedRevision) return;
    _seenUnsavedRevision = revision;
    if (isConnected) _syncOwnStrokes(resendAll: false);
  }

  /// Tells the others how this device's unsaved strokes changed since they
  /// were last told: removed (undo, discard), saved (with seq), added
  /// (redo, draft). With [resendAll], every unsaved stroke is sent again
  /// (after joining, the others may have dropped them).
  void _syncOwnStrokes({required bool resendAll}) {
    final current = {for (final s in document.unsaved) s.id: s};
    final removed = <String>[];
    final savedIds = <String>{};
    for (final id in _announced) {
      if (current.containsKey(id)) continue;
      if (document.isCommitted(id)) {
        savedIds.add(id);
      } else {
        removed.add(id);
      }
    }
    final added = [
      for (final s in current.values)
        if (resendAll || !_announced.contains(s.id)) s,
    ];
    _announced = current.keys.toSet();

    for (var i = 0; i < removed.length; i += LiveLimits.maxIdsPerMessage) {
      _send(
        StrokeRemoveMessage(
          removed.sublist(
            i,
            math.min(i + LiveLimits.maxIdsPerMessage, removed.length),
          ),
        ),
      );
    }
    if (savedIds.isNotEmpty) {
      final saved = [
        for (final s in document.committed)
          if (savedIds.contains(s.id)) MapEntry(s.id, s.seq!),
      ];
      for (var i = 0; i < saved.length; i += LiveLimits.maxIdsPerMessage) {
        _send(
          StrokesSavedMessage(
            Map.fromEntries(
              saved.sublist(
                i,
                math.min(i + LiveLimits.maxIdsPerMessage, saved.length),
              ),
            ),
          ),
        );
      }
    }
    if (added.isNotEmpty) _sendStrokes(added);
  }

  void _sendBegin(ActiveStroke stroke) {
    if (!isConnected) return;
    _send(
      StrokeBeginMessage(
        id: stroke.id,
        tool: stroke.tool,
        color: stroke.color,
        width: stroke.width,
        brush: stroke.brush,
      ),
    );
    _activeSent = 0;
  }

  /// Sends the points of the active stroke that were not sent yet. Stops
  /// at the live limit (the finished strokes are then sent whole).
  void _flushPoints() {
    _pointsTimer?.cancel();
    _pointsTimer = null;
    final active = _active;
    var sent = _activeSent;
    if (active == null || sent == null || !isConnected) return;
    final total = active.points.length ~/ 2;
    while (sent! < total) {
      final count = math.min(total - sent, LiveLimits.maxPointsPerMessage);
      if ((sent + count) * 2 > LiveLimits.maxLivePointValues) break;
      _send(
        StrokePointsMessage(
          id: active.id,
          index: sent,
          points: active.points.sublist(sent * 2, (sent + count) * 2),
        ),
      );
      sent += count;
    }
    _activeSent = sent;
  }

  void _schedulePoints() {
    _pointsTimer ??= Timer(pointsInterval, _flushPoints);
  }

  void _scheduleCursor() {
    _cursorTimer ??= Timer(cursorInterval, () {
      _cursorTimer = null;
      final active = _active;
      if (active == null || active.points.length < 2) return;
      _send(
        CursorMessage(
          active.points[active.points.length - 2],
          active.points.last,
        ),
      );
    });
  }

  // --- LocalStrokeListener ---------------------------------------------------

  @override
  void localStrokeStarted(ActiveStroke stroke) {
    if (_closed) return;
    _active = stroke;
    _activeSent = null;
    _sendBegin(stroke);
    _schedulePoints();
    _scheduleCursor();
  }

  @override
  void localStrokePointsAdded(ActiveStroke stroke) {
    if (_closed) return;
    _active = stroke;
    if (_activeSent != null) _schedulePoints();
    _scheduleCursor();
  }

  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) {
    if (_closed) return;
    _active = stroke;
    _flushPoints();
    final sent = _activeSent;
    final total = stroke.points.length ~/ 2;
    if (sent != null && isConnected) {
      if (sent == total) {
        _send(
          StrokeEndMessage(
            id: stroke.id,
            count: total,
            pieceIds: [for (final p in pieces) p.id],
          ),
        );
        _announced.addAll(pieces.map((p) => p.id));
      } else {
        // Too long to stream: drop the live copy; the finished strokes
        // go out whole with the next document change.
        _send(StrokeRemoveMessage([stroke.id]));
      }
    }
    _active = null;
    _activeSent = null;
    _cursorTimer?.cancel();
    _cursorTimer = null;
  }

  @override
  void localStrokeCancelled(String id) {
    if (_closed) return;
    if (_activeSent != null) _send(StrokeRemoveMessage([id]));
    _active = null;
    _activeSent = null;
    _pointsTimer?.cancel();
    _pointsTimer = null;
    _cursorTimer?.cancel();
    _cursorTimer = null;
  }

  // --- Receiving -------------------------------------------------------------

  void _onBroadcast(String event, Map<String, dynamic> payload) {
    if (_closed) return;
    final envelope = LiveEnvelope.decode(event, payload);
    if (envelope == null) return;
    final sender = envelope.sender;
    // From this user's other device: only leaving the board matters here.
    if (sender == userId && envelope.message is! MemberRemovedMessage) return;
    if (!_members.containsKey(sender)) {
      // Maybe someone who just joined: read the members again. Only a
      // sync request is worth keeping until then.
      if (envelope.message case SyncRequestMessage(:final requestId)) {
        if (!_finished && _waitingRequests.length < 20) {
          _waitingRequests.add((sender, requestId));
        }
      }
      _membersStale();
      return;
    }
    handleMessage(sender, envelope.message);
  }

  /// Applies a decoded message from [sender], a current member.
  @visibleForTesting
  void handleMessage(String sender, LiveMessage message) {
    if (_finished &&
        message is! VoteChangedMessage &&
        message is! MemberRemovedMessage) {
      // Drawing that was still on its way: nobody can save it any more.
      return;
    }
    switch (message) {
      case StrokeBeginMessage():
        if (document.contains(message.id)) return;
        if (_book.begin(sender, message)) _publishRemoteActive();
      case StrokePointsMessage():
        if (_book.addPoints(sender, message)) {
          _publishRemoteActive();
          final last = _book[message.id]?.lastPoint;
          if (last != null) _moveCursor(sender, last);
        }
      case StrokeEndMessage():
        final pieces = _book.end(sender, message);
        _publishRemoteActive();
        if (pieces != null) _addRemote(sender, pieces);
      case StrokeRemoveMessage(:final ids):
        if (_book.remove(sender, ids)) _publishRemoteActive();
        if (document.removeRemote(ids, authorId: sender) > 0) {
          canvas.documentChanged();
        }
      case StrokesSavedMessage(:final seqById):
        final moved = document.markSaved(seqById, remoteAuthorId: sender);
        if (moved.isNotEmpty) canvas.documentChanged();
        // Saved strokes this device never saw: fetch them.
        if (seqById.keys.any((id) => !document.isCommitted(id))) {
          unawaited(_repair());
        }
      case StrokesAddMessage(:final strokes):
        _addRemote(sender, strokes);
      case SyncRequestMessage(:final requestId):
        _answer(sender, requestId);
        items?.liveSyncRequested(sender);
      case SyncResponseMessage(:final to, :final strokes):
        if (to == userId) _addRemote(sender, strokes);
      case CursorMessage(:final x, :final y):
        _moveCursor(sender, Offset(x, y));
      case VoteChangedMessage():
        onVotesChanged?.call();
      case MemberRemovedMessage(:final memberId):
        if (memberId == userId) {
          onMembershipDoubt?.call();
        } else {
          _membersStale();
        }
      case LiveItemMessage():
        items?.liveItemMessage(sender, message);
      case LiveRoundMessage():
        // Handled by the session of the challenge, which owns the channel.
        break;
    }
  }

  void _addRemote(String sender, List<Stroke> strokes) {
    var added = false;
    var bookChanged = false;
    for (final stroke in strokes) {
      if (_book.remove(sender, [stroke.id])) bookChanged = true;
      if (document.remoteCount >= _kMaxRemoteStrokes) break;
      if (document.addRemote(stroke, authorId: sender)) added = true;
    }
    if (bookChanged) _publishRemoteActive();
    if (added) canvas.documentChanged();
  }

  void _publishRemoteActive() {
    canvas.setRemoteActive([
      for (final s in _book.strokes)
        if (s.points.isNotEmpty)
          ActiveStroke(
            id: s.id,
            tool: s.tool,
            color: s.color,
            width: s.width,
            points: s.points,
            brush: s.brush,
          ),
    ]);
  }

  /// Answers a sync request once, after a random delay, with this
  /// device's unsaved strokes and the stroke it is drawing.
  void _answer(String requester, String requestId) {
    if (_answered.contains(requestId)) return;
    _answered.add(requestId);
    if (_answered.length > 100) _answered.removeAt(0);

    final (min, max) = syncDelay;
    final spread = max.inMicroseconds - min.inMicroseconds;
    final delay = Duration(
      microseconds:
          min.inMicroseconds + (spread > 0 ? _random.nextInt(spread) : 0),
    );
    late final Timer timer;
    timer = Timer(delay, () {
      _syncTimers.remove(timer);
      if (_closed || !isConnected) return;
      final unsaved = document.unsaved;
      for (final batch in strokeMessageBatches(unsaved)) {
        _send(
          SyncResponseMessage(
            requestId: requestId,
            to: requester,
            strokes: batch,
          ),
        );
      }
      // The stroke being drawn: from its first point (receivers that have
      // it already ignore the repeat).
      final active = _active;
      final sent = _activeSent;
      if (active != null && sent != null) {
        _send(
          StrokeBeginMessage(
            id: active.id,
            tool: active.tool,
            color: active.color,
            width: active.width,
            brush: active.brush,
          ),
        );
        for (var i = 0; i < sent; i += LiveLimits.maxPointsPerMessage) {
          final end = math.min(i + LiveLimits.maxPointsPerMessage, sent);
          _send(
            StrokePointsMessage(
              id: active.id,
              index: i,
              points: active.points.sublist(i * 2, end * 2),
            ),
          );
        }
      }
    });
    _syncTimers.add(timer);
  }

  // --- Presence --------------------------------------------------------------

  void _onPresence(List<Map<String, dynamic>> presences) {
    if (_closed) return;
    final present = <String>{};
    for (final p in presences) {
      final id = p['user_id'];
      if (id is String && id.isNotEmpty && id.length <= 64) present.add(id);
    }
    present.remove(userId);

    if (present.any((id) => !_members.containsKey(id))) _membersStale();

    final left = _present.difference(present);
    if (left.isNotEmpty) {
      // Their unsaved strokes are on their device; they come back with
      // them when they rejoin.
      var bookChanged = false;
      var documentChanged = false;
      for (final id in left) {
        bookChanged = _book.removeAuthor(id) || bookChanged;
        documentChanged = document.removeRemoteOf(id) > 0 || documentChanged;
        _dropCursor(id);
      }
      if (bookChanged) _publishRemoteActive();
      if (documentChanged) canvas.documentChanged();
      items?.liveMembersLeft(left);
      // They may have left the board (and taken their vote with them).
      _membersStale();
      onVotesChanged?.call();
    }
    _present = present;
    notifyListeners();
  }

  // --- Cursors ---------------------------------------------------------------

  void _moveCursor(String userId, Offset position) {
    final cursor = _cursors.putIfAbsent(
      userId,
      () => LiveCursor(userId: userId, position: position),
    );
    cursor
      ..position = position
      ..visible = true;
    cursor._drop?.cancel();
    cursor._fade?.cancel();
    cursor._fade = Timer(cursorFade, () {
      cursor.visible = false;
      _cursorSignal.ping();
      // Gone once the fade animation is over.
      cursor._drop = Timer(const Duration(milliseconds: 400), () {
        if (identical(_cursors[userId], cursor)) _cursors.remove(userId);
        _cursorSignal.ping();
      });
    });
    _cursorSignal.ping();
  }

  void _dropCursor(String userId) {
    final cursor = _cursors.remove(userId);
    if (cursor == null) return;
    cursor._fade?.cancel();
    cursor._drop?.cancel();
    _cursorSignal.ping();
  }
}
