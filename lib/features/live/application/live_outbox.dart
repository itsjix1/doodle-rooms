import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:clock/clock.dart';

import '../../canvas/application/canvas_controller.dart';
import '../../canvas/domain/drawing_document.dart';
import '../../canvas/domain/stroke.dart';
import '../domain/live_protocol.dart';
import 'live_pacer.dart';

/// What this device has to tell the others, and when.
///
/// About strokes it keeps no messages but what the others do not know yet, and
/// makes each message at the moment it goes out. So a stroke that was undone
/// while it waited is never sent, several that were finished meanwhile go out
/// together, and a slow or lost connection leaves no queue behind.
///
/// Any message may be lost. The others notice by the ids that come with later
/// ones ([StrokeNews.recent]) and ask ([asked]). When nothing follows,
/// [_remind] repeats the latest changes a few times.
class LiveOutbox implements PacedSource {
  LiveOutbox({required this.document, required this.onSend}) {
    pacer = LivePacer(this);
    for (final stroke in document.unsaved) {
      _unsaved.add(stroke.id);
      _finished.add(stroke.id);
    }
  }

  final DrawingDocument document;

  /// Hands a message to the channel.
  final void Function(LiveMessage message) onSend;

  late final LivePacer pacer;

  /// Every device in the room understands [StrokeNews].
  bool everyoneReadsNews = false;

  /// After the last change, these long after each other.
  static const List<Duration> _reminders = [
    Duration(milliseconds: 1000),
    Duration(milliseconds: 1500),
    Duration(milliseconds: 2500),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  /// How long an undo or a save is repeated.
  static const Duration _remembered = Duration(seconds: 30);

  /// With a finger that does not move, the last points are sent again after
  /// this long, so that the others know that the stroke goes on.
  static const Duration _keepAlive = Duration(seconds: 2);

  /// A stroke is not sent again within this time, however many ask for it.
  static const Duration _answerPause = Duration(milliseconds: 600);

  /// Ids that come with a message, and with a reminder.
  static const int _recentIds = LiveLimits.maxStrokesPerMessage;
  static const int _remindedIds = 200;

  bool _open = false;

  // --- Anything ------------------------------------------------------------

  final List<LiveMessage> _urgent = [];

  /// Where the items being moved are now, by item.
  final Map<String, ItemUpsertMessage> _moves = {};

  /// Sends [message] as soon as the budget allows. False when the channel is
  /// not joined.
  bool send(LiveMessage message) {
    if (!_open) return false;
    switch (message) {
      case ItemUpsertMessage(moving: true):
        // Only the last position counts.
        _moves[message.itemId] = message;
      case LiveItemMessage(:final itemId):
        if (message is! ItemLockMessage) _moves.remove(itemId);
        if (message is ItemUpsertMessage) {
          _urgent.removeWhere(
            (m) => m is ItemUpsertMessage && m.itemId == itemId,
          );
        }
        _urgent.add(message);
      case _:
        _urgent.add(message);
    }
    pacer.wake();
    return true;
  }

  // --- Finished strokes ------------------------------------------------------

  /// The unsaved strokes, in drawing order.
  final Set<String> _unsaved = {};

  /// Strokes to send, whole.
  final Set<String> _finished = {};

  /// Strokes the others may have, or be following.
  final Set<String> _known = {};

  /// Strokes to take back, and to announce as saved.
  final Set<String> _toRemove = {};
  final Set<String> _toSave = {};

  /// Those the others were told about lately.
  final Map<String, DateTime> _removed = {};
  final Map<String, DateTime> _saved = {};

  /// Strokes sent lately, the latest one last.
  final LinkedHashSet<String> _sent = LinkedHashSet();

  final Map<String, DateTime> _answeredAt = {};

  final List<_SyncAnswer> _answers = [];

  int _lastStamp = 0;

  /// Also grows when the app was started again in between.
  int _stamp() =>
      _lastStamp = math.max(_lastStamp + 1, clock.now().millisecondsSinceEpoch);

  /// The unsaved strokes of [document] changed. Also to be called while the
  /// channel is lost.
  void documentChanged() {
    final now = {for (final s in document.unsaved) s.id};
    final gone = [
      for (final id in _unsaved)
        if (!now.contains(id)) id,
    ];
    for (final id in gone) {
      _unsaved.remove(id);
      _finished.remove(id);
      _sent.remove(id);
      final known = _known.remove(id);
      if (document.isCommitted(id)) {
        _toSave.add(id);
      } else if (known) {
        _toRemove.add(id);
      }
    }
    for (final id in now) {
      if (!_unsaved.add(id)) continue;
      _finished.add(id);
      // Taken back and drawn again. Whether the others know the first is not
      // sure: they have to hear of it if this one is taken back as well.
      final wasThere = _toRemove.remove(id);
      final wasTold = _removed.remove(id) != null;
      if (wasThere || wasTold) _known.add(id);
    }
    pacer.wake();
  }

  /// Sends every unsaved stroke again: the others may have dropped them.
  void resendAll() {
    _answers.clear();
    _finished.addAll(_unsaved);
    _restartActive();
    pacer.wake();
  }

  /// Sends every unsaved stroke to [to], who just joined.
  void answerSync(String requestId, String to) {
    _restartActive();
    // What is about to be sent to everybody reaches them too.
    final ids = [
      for (final id in _unsaved)
        if (!_finished.contains(id)) id,
    ];
    if (ids.isNotEmpty) {
      if (_answers.isEmpty) {
        _answers.add(_SyncAnswer(requestId, to, ids.toSet()));
      } else {
        // Once for all who ask, instead of once for each.
        _answers.clear();
        _finished.addAll(_unsaved);
      }
    }
    pacer.wake();
  }

  /// A member does not have these strokes. Returns whether any of them is
  /// from this device.
  bool asked(Iterable<String> ids) {
    final now = clock.now();
    _answeredAt.removeWhere((_, at) => now.difference(at).abs() > _answerPause);
    var ours = false;
    for (final id in ids) {
      final active = _active?.id == id;
      final known =
          active ||
          _unsaved.contains(id) ||
          _removed.containsKey(id) ||
          _saved.containsKey(id) ||
          document.isCommitted(id);
      if (!known) continue;
      ours = true;
      if (_answeredAt.containsKey(id)) continue;
      _answeredAt[id] = now;
      if (active) {
        _repeatPoints = true;
      } else if (_unsaved.contains(id)) {
        _finished.add(id);
      } else if (document.isCommitted(id)) {
        _toSave.add(id);
      } else {
        _toRemove.add(id);
      }
    }
    if (ours) pacer.wake();
    return ours;
  }

  // --- The stroke being drawn ------------------------------------------------

  ActiveStroke? _active;

  /// Its begin was sent on this connection.
  bool _begun = false;

  /// Points sent, and where the batch before the next one starts.
  int _pointsSent = 0;
  int _batchStart = 0;
  DateTime? _pointsAt;
  bool _repeatPoints = false;

  /// The pen moved since the last cursor message.
  bool _cursorMoved = false;

  /// The stroke that ended last, if the others are following it.
  ({String id, int count, List<String> pieces})? _ended;

  void strokeStarted(ActiveStroke stroke) {
    _active = stroke;
    _begun = false;
    _pointsSent = 0;
    _batchStart = 0;
    _repeatPoints = false;
    _cursorMoved = false;
    pacer.wake();
  }

  void strokeGrew(ActiveStroke stroke) {
    _active = stroke;
    _cursorMoved = true;
    pacer.wake();
  }

  /// [stroke] became [pieces], which are in the document already. The others
  /// follow it only if it was told to have started: a shape is not.
  void strokeEnded(ActiveStroke stroke, List<Stroke> pieces) {
    final isFollowed = _begun && _active?.id == stroke.id;
    _active = null;
    _ended = isFollowed
        ? (
            id: stroke.id,
            count: stroke.points.length ~/ 2,
            pieces: [for (final p in pieces) p.id],
          )
        : null;
    documentChanged();
  }

  void strokeCancelled(String id) {
    _active = null;
    if (_known.remove(id)) _toRemove.add(id);
    pacer.wake();
  }

  /// Sends the stroke being drawn from its first point again, for someone who
  /// has nothing of it. A long one goes on where it is, or everybody would
  /// wait for the repetition: it comes whole when it is finished.
  void _restartActive() {
    if (_active == null) return;
    _begun = false;
    if (_pointsSent > LiveLimits.maxPointsPerMessage * 2) return;
    _pointsSent = 0;
    _batchStart = 0;
  }

  // --- Connection --------------------------------------------------------------

  Timer? _syncRetry;

  /// The channel is joined; [again] when it was before.
  void start({required bool again, SyncRequestMessage? sync}) {
    _open = true;
    if (sync != null) {
      _urgent.add(sync);
      _askAgain(sync, const [Duration(seconds: 2), Duration(seconds: 4)]);
      resendAll();
    }
    pacer.start(again: again);
  }

  /// Members who answered the request already ignore it when it is repeated.
  void _askAgain(SyncRequestMessage sync, List<Duration> waits) {
    _syncRetry?.cancel();
    if (waits.isEmpty) return;
    _syncRetry = Timer(waits.first, () {
      send(sync);
      _askAgain(sync, waits.sublist(1));
    });
  }

  /// The channel is lost. What the others have to know about strokes is told
  /// after the next join.
  void stop() {
    _open = false;
    _syncRetry?.cancel();
    _reminder?.cancel();
    pacer.stop();
    _moves.clear();
    _answers.clear();
    // Changes of items still count; the rest is about a moment that is over.
    _urgent.removeWhere(
      (m) => m is! ItemUpsertMessage && m is! ItemRemoveMessage,
    );
    _begun = false;
    _ended = null;
  }

  /// Nothing about the drawing is sent any more; other messages still are.
  void stopDrawing() {
    _drawing = false;
    _syncRetry?.cancel();
    _reminder?.cancel();
    _active = null;
    _ended = null;
    _finished.clear();
    _toRemove.clear();
    _toSave.clear();
    _answers.clear();
    _unsaved.clear();
    _known.clear();
    _sent.clear();
    _remindIds = false;
  }

  bool _drawing = true;

  /// The room closes: what is urgent goes out now or never.
  void close() {
    if (_open) {
      while (hasUrgent) {
        sendUrgent();
      }
    }
    stop();
    stopDrawing();
  }

  // --- Reminders ---------------------------------------------------------------

  Timer? _reminder;
  bool _remindIds = false;

  /// The others were told about a change.
  void _told() => _remindLater(0);

  void _remindLater(int stage) {
    _reminder?.cancel();
    if (!_drawing || stage >= _reminders.length) return;
    _reminder = Timer(_reminders[stage], () {
      _remind();
      _remindLater(stage + 1);
    });
  }

  void _remind() {
    final now = clock.now();
    bool old(String _, DateTime at) => now.difference(at).abs() > _remembered;
    _removed.removeWhere(old);
    _saved.removeWhere(old);
    _toRemove.addAll(_removed.keys);
    _toSave.addAll(_saved.keys);
    _remindIds = _sent.isNotEmpty;
    pacer.wake();
  }

  // --- PacedSource ---------------------------------------------------------------

  @override
  bool get hasUrgent =>
      _urgent.isNotEmpty || _toRemove.isNotEmpty || _toSave.isNotEmpty;

  @override
  void sendUrgent() {
    if (_urgent.isNotEmpty) {
      onSend(_urgent.removeAt(0));
    } else if (_toRemove.isNotEmpty) {
      _sendRemoved();
    } else if (_toSave.isNotEmpty) {
      _sendSaved();
    }
  }

  void _sendRemoved() {
    final ids = _toRemove.take(LiveLimits.maxIdsPerMessage).toList();
    _toRemove.removeAll(ids);
    final now = clock.now();
    var isNew = false;
    for (final id in ids) {
      _removed.putIfAbsent(id, () {
        isNew = true;
        return now;
      });
    }
    onSend(StrokeRemoveMessage(ids, stamp: _stamp()));
    if (isNew) _told();
  }

  void _sendSaved() {
    final ids = _toSave.take(LiveLimits.maxIdsPerMessage).toList();
    _toSave.removeAll(ids);
    final now = clock.now();
    var isNew = false;
    final seqs = <String, int>{};
    final orders = <String, int>{};
    for (final id in ids) {
      final stroke = document[id];
      if (stroke == null || !stroke.isSaved) continue;
      seqs[id] = stroke.seq!;
      orders[id] = stroke.paintOrder!;
      _saved.putIfAbsent(id, () {
        isNew = true;
        return now;
      });
    }
    if (seqs.isEmpty) return;
    onSend(StrokesSavedMessage(seqs, paintOrders: orders));
    if (isNew) _told();
  }

  /// The ones that may go out now take turns, so that none waits for all of
  /// another.
  late final List<({Duration? Function() due, void Function() send})> _turns = [
    (due: _finishedDue, send: _sendFinished),
    (due: _pointsDue, send: _sendPoints),
    (due: _movesDue, send: _sendMove),
    (due: _answersDue, send: _sendAnswer),
    (due: _remindDue, send: _sendReminder),
  ];
  int _turn = 0;

  @override
  Duration? get due {
    Duration? first;
    for (final turn in _turns) {
      final due = turn.due();
      if (due == Duration.zero) return due;
      if (due != null && (first == null || due < first)) first = due;
    }
    return first;
  }

  @override
  void sendNext() {
    for (var i = 0; i < _turns.length; i++) {
      final turn = _turns[(_turn + i) % _turns.length];
      if (turn.due() != Duration.zero) continue;
      _turn = (_turn + i + 1) % _turns.length;
      turn.send();
      return;
    }
  }

  Duration? _finishedDue() => _finished.isEmpty ? null : Duration.zero;

  /// The next of [ids] that fit in a message, in the order they are in the
  /// document. Those are no longer in [ids].
  List<Stroke> _take(Set<String> ids) {
    final next = <Stroke>[];
    for (final stroke in document.unsaved) {
      if (!ids.contains(stroke.id)) continue;
      next.add(stroke);
      if (next.length == LiveLimits.maxStrokesPerMessage) break;
    }
    if (next.isEmpty) {
      ids.clear();
      return next;
    }
    final batch = strokeMessageBatches(next).first;
    ids.removeAll(batch.map((s) => s.id));
    return batch;
  }

  StrokeNews _newsOf(List<Stroke> strokes) {
    final ids = {for (final s in strokes) s.id};
    final recent = _latest(_recentIds, except: ids);
    _known.addAll(ids);
    _sent
      ..removeAll(ids)
      ..addAll(ids);
    while (_sent.length > _remindedIds) {
      _sent.remove(_sent.first);
    }
    return StrokeNews(stamp: _stamp(), recent: recent);
  }

  List<String> _latest(int most, {Set<String> except = const {}}) {
    final ids = [
      for (final id in _sent)
        if (!except.contains(id)) id,
    ];
    return ids.length <= most ? ids : ids.sublist(ids.length - most);
  }

  void _sendFinished() {
    final ended = _ended;
    _ended = null;
    final waiting = _finished.length;
    final strokes = _take(_finished);
    if (strokes.isEmpty) return;
    // The end of the stroke they are following, unless there is more to send
    // than that. An app up to 1.3.1 needs all the points for it, or the stroke
    // as in the other message.
    final isEnd =
        everyoneReadsNews &&
        ended != null &&
        waiting == ended.pieces.length &&
        strokes.first.id == ended.id &&
        ended.count * 2 <= LiveLimits.maxLivePointValues;
    if (isEnd && strokes.length < ended.pieces.length) {
      // Too large for one message: the strokes follow.
      _finished.addAll(ended.pieces);
      onSend(
        StrokeEndMessage(
          id: ended.id,
          count: ended.count,
          pieceIds: ended.pieces,
          paintOrder: strokes.first.paintOrder,
          news: StrokeNews(stamp: _stamp(), recent: _latest(_recentIds)),
        ),
      );
      return;
    }
    final news = _newsOf(strokes);
    onSend(
      isEnd
          ? StrokeEndMessage(
              id: ended.id,
              count: ended.count,
              pieceIds: ended.pieces,
              strokes: strokes,
              news: news,
            )
          : StrokesAddMessage(strokes, news: news),
    );
    _told();
  }

  Duration? _answersDue() => _answers.isEmpty ? null : Duration.zero;

  void _sendAnswer() {
    final answer = _answers.first;
    final strokes = _take(answer.ids);
    if (answer.ids.isEmpty) _answers.removeAt(0);
    if (strokes.isEmpty) return;
    onSend(
      SyncResponseMessage(
        requestId: answer.requestId,
        to: answer.to,
        strokes: strokes,
        news: _newsOf(strokes),
      ),
    );
    _told();
  }

  Duration? _remindDue() => _remindIds ? Duration.zero : null;

  void _sendReminder() {
    _remindIds = false;
    final recent = _latest(_remindedIds);
    if (recent.isEmpty) return;
    onSend(
      StrokesAddMessage(
        const [],
        news: StrokeNews(stamp: _stamp(), recent: recent),
      ),
    );
  }

  Duration? _movesDue() => _moves.isEmpty ? null : Duration.zero;

  void _sendMove() => onSend(_moves.remove(_moves.keys.first)!);

  static const int _mostPoints = LiveLimits.maxLivePointValues ~/ 2;

  Duration? _pointsDue() {
    final active = _active;
    if (active == null) return null;
    if (!_begun) return Duration.zero;
    final total = active.points.length ~/ 2;
    final tooLong = total > _mostPoints;
    final hasNews = tooLong
        ? _pointsSent < _mostPoints || _cursorMoved
        : _pointsSent < total || _repeatPoints;
    final since = clock.now().difference(_pointsAt!);
    if (since.isNegative) return Duration.zero;
    final wait = (hasNews ? pacer.interval : _keepAlive) - since;
    return wait.isNegative ? Duration.zero : wait;
  }

  void _sendPoints() {
    final active = _active!;
    final points = active.points;
    final total = math.min(points.length ~/ 2, _mostPoints);
    _pointsAt = clock.now();
    _repeatPoints = false;
    if (!_begun) {
      _begun = true;
      _known.add(active.id);
      final isNew = _pointsSent == 0 || _pointsSent > total;
      final count = isNew ? math.min(total, LiveLimits.maxRepeatedPoints) : 0;
      if (isNew) {
        _batchStart = 0;
        _pointsSent = count;
      }
      onSend(
        StrokeBeginMessage(
          id: active.id,
          tool: active.tool,
          color: active.color,
          width: active.width,
          brush: active.brush,
          points: points.sublist(0, count * 2),
        ),
      );
      // An app up to 1.3.1 does not look at the points of this message.
      if (count > 1 && !everyoneReadsNews) _repeatPoints = true;
      return;
    }
    if (_pointsSent >= _mostPoints) {
      _cursorMoved = false;
      onSend(CursorMessage(points[points.length - 2], points.last));
      return;
    }
    final from = math.max(
      _batchStart,
      _pointsSent - LiveLimits.maxRepeatedPoints,
    );
    final to = math.min(total, from + LiveLimits.maxPointsPerMessage);
    // Without new points, the same ones again next time.
    if (to > _pointsSent) _batchStart = _pointsSent;
    _pointsSent = to;
    onSend(
      StrokePointsMessage(
        id: active.id,
        index: from,
        points: points.sublist(from * 2, to * 2),
        style: (
          tool: active.tool,
          color: active.color,
          width: active.width,
          brush: active.brush,
        ),
      ),
    );
  }
}

class _SyncAnswer {
  _SyncAnswer(this.requestId, this.to, this.ids);

  final String requestId;
  final String to;
  final Set<String> ids;
}
