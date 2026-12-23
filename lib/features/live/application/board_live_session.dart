import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:clock/clock.dart';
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
import 'live_author.dart';
import 'live_diagnostics.dart';
import 'live_outbox.dart';
import 'live_repairs.dart';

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
/// - While drawing: `stroke_begin`, then `stroke_points` with the new points
///   and those of the message before, then `stroke_end` with the finished
///   strokes as they will be saved. How often is up to the [LivePacer], which
///   keeps the room within the messages a second Realtime allows. Receivers
///   show the points bit by bit until the next ones come, and the pen where
///   the last one shown is.
/// - Unsaved strokes are kept in step by telling the others what they do not
///   know yet ([LiveOutbox]): `stroke_remove` for undo and discard,
///   `strokes_saved` (id, seq and paint order) after saving, `strokes_add`
///   (whole strokes) after a redo, for a restored draft, and for strokes that
///   were finished while others were still waiting to be sent.
/// - Finished strokes come with the paint order their author's device gave
///   them, so every device paints them in the same order, whenever they arrive
///   and whether or not they are saved (see [DrawingDocument]).
/// - Any message can get lost. Finished strokes come with the ids of the ones
///   before; after the last one, the ids are repeated a few times. Whoever does
///   not have one, or has heard nothing of a stroke in progress for
///   [silenceLimit], asks its author with `strokes_request` ([LiveRepairs]).
///   A stamp in the messages tells which of two about a stroke is the newer.
/// - On every join: `sync_request`; every member with unsaved strokes
///   answers once, after a random delay so they do not all answer at the
///   same moment, with `sync_response`. The joiner also sends all of its
///   own unsaved strokes again, and the stroke it is drawing. After a lost
///   connection everything starts slowly.
/// - Gap repair on every join: committed strokes after the last seq read
///   from the server are fetched again. Everything is keyed by stroke id,
///   so duplicates from any path are ignored.
///
/// Apps up to 1.3.1 know nothing of the ids, the stamps, `strokes_request` and
/// the strokes in `stroke_end`. While one is in the room, finished strokes are
/// sent as `strokes_add`, which they understand. Their strokes have no paint
/// order: they go on top as they arrive, and where the server puts them once
/// they are saved.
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
    this.cursorFade = const Duration(milliseconds: 1500),
    this.syncDelay = (
      const Duration(milliseconds: 50),
      const Duration(milliseconds: 400),
    ),
    this.repairRetryDelay = const Duration(seconds: 3),
    this.presenceGrace = const Duration(seconds: 10),
    this.silenceLimit = const Duration(seconds: 3),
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

  final Duration cursorFade;

  /// Shortest and longest wait before answering a `sync_request`.
  final (Duration, Duration) syncDelay;
  final Duration repairRetryDelay;

  /// How long the others are still shown in the room after this device
  /// lost the channel; after that nobody knows, and they are shown away.
  final Duration presenceGrace;

  /// How long nothing may be heard of a stroke in progress before its author
  /// is asked about it.
  final Duration silenceLimit;

  /// Someone counts as drawing for this long after their last message.
  static const Duration _drawingFor = Duration(seconds: 3);

  /// Received points are shown this often.
  static const Duration _frame = Duration(milliseconds: 16);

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

  /// What the others are told.
  late final LiveOutbox _outbox = LiveOutbox(
    document: document,
    onSend: _sendNow,
  );

  /// Asks for what did not arrive.
  late final LiveRepairs _repairs = LiveRepairs(
    onAsk: _askFor,
    isMissing: _isMissing,
    onGivenUp: _giveUpOn,
    random: _random,
  );

  late int _seenUnsavedRevision;

  final Map<String, LiveAuthor> _authors = {};
  LiveAuthor _authorOf(String userId) =>
      _authors.putIfAbsent(userId, LiveAuthor.new);

  /// Devices on the channel, this one included. Until presence tells, every
  /// member could be there.
  late int _devices = _members.length;

  /// Members whose app is 1.3.1 or older, as far as they were seen.
  final Set<String> _olderApps = {};

  Timer? _showTimer;
  Timer? _silenceTimer;
  Timer? _goneTimer;
  bool _away = false;

  LiveDiagnostics? get _diagnostics => _channel?.diagnostics;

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
        ...kLivePresence,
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
    _outbox.close();
    _stopDrawing();
    final channel = _channel;
    _channel = null;
    notifyListeners();
    await channel?.close();
  }

  /// Nothing drawn here is sent any more, and nothing the others are
  /// drawing is shown.
  void _stopDrawing() {
    _outbox.stopDrawing();
    _repairs.clear();
    _showTimer?.cancel();
    _showTimer = null;
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _goneTimer?.cancel();
    _goneTimer = null;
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
    for (final id in gone) {
      _authors.remove(id);
      _olderApps.remove(id);
      _repairs.forgetAuthor(id);
    }
    _shareBudget();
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
      final again = _joinedBefore;
      _joinedBefore = true;
      _status = LiveStatus.connected;
      _presenceLost?.cancel();
      _presenceLost = null;
      _onJoined(again: again);
    } else {
      _status = LiveStatus.reconnecting;
      _presenceLost ??= Timer(presenceGrace, _forgetPresence);
      _outbox.stop();
      _repairs.clear();
    }
    notifyListeners();
  }

  /// Lost for a while: who is in the room is not known any more.
  void _forgetPresence() {
    _presenceLost = null;
    if (_closed || isConnected || _present.isEmpty) return;
    // Those who are not there after the next join have left meanwhile.
    for (final id in _present) {
      _authorOf(id).isGone = true;
    }
    _present = {};
    notifyListeners();
  }

  @override
  void setAway(bool away) {
    if (_closed) return;
    unawaited(_channel?.setTracked(!away));
    // To the others it looked as if this user had left: they dropped the
    // unsaved strokes.
    if (_away && !away && isConnected && !_finished) _outbox.resendAll();
    _away = away;
  }

  void _onJoined({required bool again}) {
    if (_finished) {
      _outbox.start(again: again);
      unawaited(_repair());
      return;
    }
    _outbox.start(again: again, sync: SyncRequestMessage(_newRequestId()));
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
            _nowCommitted(page.map((s) => s.id));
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

  void _sendNow(LiveMessage message) {
    final channel = _channel;
    if (channel == null || !isConnected) return;
    final envelope = LiveEnvelope(userId, message);
    unawaited(channel.send(envelope.event, envelope.toPayload()));
  }

  /// Sends a message about a scrapbook item. False when it was dropped
  /// because the channel is not connected.
  bool sendItem(LiveItemMessage message) => _outbox.send(message);

  @override
  void sendVoteChanged() => _outbox.send(const VoteChangedMessage());

  @override
  void sendMemberRemoved(String memberId) =>
      _outbox.send(MemberRemovedMessage(memberId));

  void _onCanvasChanged() {
    final revision = document.unsavedRevision;
    if (revision == _seenUnsavedRevision) return;
    _seenUnsavedRevision = revision;
    _outbox.documentChanged();
  }

  /// Tells the pacer how many share the messages a second.
  void _shareBudget() {
    final now = clock.now();
    var drawing = 1;
    for (final author in _authors.values) {
      final at = author.activeAt;
      if (at != null && now.difference(at).abs() < _drawingFor) drawing++;
    }
    _outbox
      ..pacer.share(devices: _devices, drawing: drawing)
      ..everyoneReadsNews =
          _present.isNotEmpty && !_olderApps.any(_members.containsKey);
  }

  // --- LocalStrokeListener ---------------------------------------------------

  @override
  void localStrokeStarted(ActiveStroke stroke) {
    if (_closed) return;
    _shareBudget();
    _outbox.strokeStarted(stroke);
  }

  @override
  void localStrokePointsAdded(ActiveStroke stroke) {
    if (_closed) return;
    _outbox.strokeGrew(stroke);
  }

  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) {
    if (_closed) return;
    _shareBudget();
    _outbox.strokeEnded(stroke, pieces);
  }

  @override
  void localStrokeCancelled(String id) {
    if (_closed) return;
    _outbox.strokeCancelled(id);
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
    _noteActivity(sender, message);
    switch (message) {
      case StrokeBeginMessage():
        if (!_mayDraw(sender, message.id)) return;
        if (_book.begin(sender, message)) {
          _inProgress(sender, message.id);
          _publishRemoteActive();
          _followPen(sender);
        } else if (message.points.isNotEmpty) {
          // Sent again for someone who just joined, with the points so far.
          _addPoints(
            sender,
            StrokePointsMessage(
              id: message.id,
              index: 0,
              points: message.points,
              style: message.style,
            ),
          );
        }
      case StrokePointsMessage():
        if (!_mayDraw(sender, message.id)) return;
        _addPoints(sender, message);
        _repairs.found(message.id);
      case StrokeEndMessage(:final news):
        final pieces = message.strokes ?? _book.end(sender, message);
        if (pieces != null) {
          _addRemote(sender, pieces, news);
        } else {
          _publishRemoteActive();
          if (news.stamp != null) _lookFor(sender, message.pieceIds, news);
        }
        _lookFor(sender, news.recent, news);
      case StrokeRemoveMessage(:final ids, :final stamp):
        final author = _authorOf(sender);
        final taken = [
          for (final id in ids)
            if (author.mayRemove(id, stamp)) id,
        ];
        for (final id in taken) {
          author.removed(id, stamp);
          _repairs.found(id);
        }
        if (_book.remove(sender, taken)) _publishRemoteActive();
        if (document.removeRemote(taken, authorId: sender) > 0) {
          canvas.documentChanged();
        }
      case StrokesSavedMessage(:final seqById, :final paintOrders):
        final moved = document.markSaved(
          seqById,
          paintOrders: paintOrders,
          remoteAuthorId: sender,
        );
        if (moved.isNotEmpty) canvas.documentChanged();
        _nowCommitted(moved);
        // Saved strokes this device never saw, or whose paint order only the
        // server knows: fetch them.
        if (seqById.keys.any((id) => !document.isCommitted(id)) ||
            moved.any((id) => document[id]!.paintOrder != paintOrders[id])) {
          unawaited(_repair());
        }
      case StrokesAddMessage(:final strokes, :final news):
        _addRemote(sender, strokes, news);
        _lookFor(sender, news.recent, news);
      case StrokesRequestMessage(:final to, :final ids):
        if (to != userId) {
          _repairs.askedByOther(ids);
        } else if (_outbox.asked(ids)) {
          _diagnostics?.repairAnswered();
        }
      case SyncRequestMessage(:final requestId):
        _answer(sender, requestId);
        items?.liveSyncRequested(sender);
      case SyncResponseMessage(:final to, :final strokes, :final news):
        if (to != userId) return;
        _addRemote(sender, strokes, news);
        _lookFor(sender, news.recent, news);
      case CursorMessage(:final x, :final y):
        _book.heard(sender);
        // Apps up to 1.3.1 send both; the points are shown a little later.
        if (!_authorOf(sender).sendsPoints) _moveCursor(sender, Offset(x, y));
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

  void _addPoints(String sender, StrokePointsMessage message) {
    final time = _authorOf(sender).pointsReceived();
    final known = _book[message.id];
    final hadGap = known?.hasGap ?? false;
    if (!_book.addPoints(sender, message, over: time)) return;
    if (known == null) _inProgress(sender, message.id);
    if (!hadGap && _book[message.id]!.hasGap) _diagnostics?.gap();
    _publishRemoteActive();
    _followPen(sender);
    _showPoints();
  }

  /// Takes in who draws, and with what app.
  void _noteActivity(String sender, LiveMessage message) {
    final author = _authorOf(sender);
    switch (message) {
      case StrokeBeginMessage() ||
          StrokePointsMessage() ||
          StrokeEndMessage() ||
          CursorMessage() ||
          ItemUpsertMessage(moving: true):
        author.activeAt = clock.now();
      case StrokesAddMessage(:final strokes) when strokes.isNotEmpty:
        author.activeAt = clock.now();
      case SyncRequestMessage():
        // They joined just now.
        author.isGone = false;
        return;
      case _:
        return;
    }
    switch (message) {
      case StrokePointsMessage(:final style):
        author.readsNews = style != null;
      case StrokeEndMessage(:final news) || StrokesAddMessage(:final news):
        author.readsNews = news.stamp != null;
      case _:
        break;
    }
    if (author.isGone) _dropGoneLater();
    _shareBudget();
  }

  /// Whether a message about the stroke [id] being drawn still counts: not
  /// when it is finished or was taken back.
  bool _mayDraw(String sender, String id) =>
      !document.contains(id) && !_authorOf(sender).isRemoved(id);

  /// [sender] started the stroke [id]. They draw one at a time: whatever else
  /// of theirs is in progress has ended, and that message is late or lost.
  void _inProgress(String sender, String id) {
    if (_authorOf(sender).readsNews) {
      for (final stroke in _book.strokes) {
        if (stroke.authorId == sender && stroke.id != id) {
          _repairs.add(sender, stroke.id);
        }
      }
    }
    _silenceTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkSilence(),
    );
  }

  /// Asks about strokes in progress that nothing was heard of.
  void _checkSilence() {
    if (_book.isEmpty) {
      _silenceTimer?.cancel();
      _silenceTimer = null;
      return;
    }
    if (!isConnected) return;
    final now = clock.now();
    for (final stroke in _book.strokes) {
      if (now.difference(stroke.heardAt).abs() < silenceLimit) continue;
      if (_authorOf(stroke.authorId).readsNews) {
        _repairs.add(stroke.authorId, stroke.id);
      }
    }
  }

  /// Asks for those of [ids], strokes [sender] has, that are not here.
  void _lookFor(String sender, List<String> ids, StrokeNews news) {
    if (document.remoteCount >= _kMaxRemoteStrokes) return;
    final author = _authorOf(sender);
    for (final id in ids) {
      if (!document.contains(id) && author.mayAdd(id, news.stamp)) {
        _repairs.add(sender, id);
      }
    }
  }

  bool _isMissing(String authorId, String id) =>
      _members.containsKey(authorId) && !document.contains(id);

  void _askFor(String authorId, List<String> ids) {
    if (_outbox.send(StrokesRequestMessage(to: authorId, ids: ids))) {
      _diagnostics?.repairAsked();
    }
  }

  /// Nobody knows how this stroke went on.
  void _giveUpOn(String authorId, String id) {
    if (_book.remove(authorId, [id])) _publishRemoteActive();
  }

  /// These strokes are saved now, whatever was known about them.
  void _nowCommitted(Iterable<String> ids) {
    final committed = ids.toSet();
    committed.forEach(_repairs.found);
    if (_book.removeWhere((s) => committed.contains(s.id))) {
      _publishRemoteActive();
    }
  }

  void _addRemote(String sender, List<Stroke> strokes, StrokeNews news) {
    final author = _authorOf(sender);
    var changed = false;
    for (final stroke in strokes) {
      final id = stroke.id;
      _repairs.found(id);
      _book.remove(sender, [id]);
      if (!author.mayAdd(id, news.stamp)) continue;
      if (document.remoteCount >= _kMaxRemoteStrokes) break;
      if (document.addRemote(stroke, authorId: sender)) {
        author.added(id, news.stamp);
        changed = true;
      }
    }
    author.tidy(document.contains);
    _publishRemoteActive();
    if (changed) canvas.documentChanged();
  }

  /// Shows the points that came in bit by bit.
  void _showPoints() {
    if (_showTimer != null || !_book.isBehind) return;
    _showTimer = Timer.periodic(_frame, (_) {
      final grown = _book.advance();
      if (!_book.isBehind) {
        _showTimer?.cancel();
        _showTimer = null;
      }
      if (grown.isEmpty) return;
      _publishRemoteActive();
      for (final stroke in grown) {
        _moveCursor(stroke.authorId, stroke.lastPoint!);
      }
    });
  }

  /// Moves the pen of [author] to the end of what they are drawing.
  void _followPen(String author) {
    final last = _book.strokes
        .where((s) => s.authorId == author)
        .lastOrNull
        ?.lastPoint;
    if (last != null) _moveCursor(author, last);
  }

  void _publishRemoteActive() {
    canvas.setRemoteActive([
      for (final s in _book.strokes)
        if (s.points.isNotEmpty)
          ActiveStroke(
            id: s.id,
            tool: s.style.tool,
            color: s.style.color,
            width: s.style.width,
            points: s.points,
            brush: s.style.brush,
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
      _outbox.answerSync(requestId, requester);
    });
    _syncTimers.add(timer);
  }

  // --- Presence --------------------------------------------------------------

  void _onPresence(List<Map<String, dynamic>> presences) {
    if (_closed) return;
    final present = <String>{};
    for (final p in presences) {
      final id = p['user_id'];
      if (id is! String || id.isEmpty || id.length > 64) continue;
      present.add(id);
      readsStrokeNews(p) ? _olderApps.remove(id) : _olderApps.add(id);
    }
    present.remove(userId);
    _devices = math.max(presences.length, present.length + 1);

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
        _authorOf(id).isGone = true;
        _repairs.forgetAuthor(id);
      }
      if (bookChanged) _publishRemoteActive();
      if (documentChanged) canvas.documentChanged();
      items?.liveMembersLeft(left);
      // They may have left the board (and taken their vote with them).
      _membersStale();
      onVotesChanged?.call();
    }
    // What those who left, or are back, saved last: when the message about it
    // got lost, or they were not connected, they do not repeat it any more.
    final came = present.difference(_present);
    if (isConnected && (left.isNotEmpty || came.isNotEmpty)) {
      unawaited(_repair());
    }
    _present = present;
    for (final id in present) {
      _authors[id]?.isGone = false;
    }
    if (_authors.values.any((author) => author.isGone)) _dropGoneLater();
    _shareBudget();
    notifyListeners();
  }

  /// Something came in from a member who left, or members left while this
  /// device was not connected: takes their strokes away unless they are back
  /// soon.
  void _dropGoneLater() {
    _goneTimer ??= Timer(const Duration(seconds: 3), () {
      _goneTimer = null;
      if (!isConnected) return;
      var bookChanged = false;
      var documentChanged = false;
      for (final MapEntry(key: id, value: author) in _authors.entries) {
        if (!author.isGone) continue;
        bookChanged = _book.removeAuthor(id) || bookChanged;
        documentChanged = document.removeRemoteOf(id) > 0 || documentChanged;
        _repairs.forgetAuthor(id);
        _dropCursor(id);
      }
      if (bookChanged) _publishRemoteActive();
      if (documentChanged) canvas.documentChanged();
    });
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
