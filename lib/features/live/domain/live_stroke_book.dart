import 'dart:math' as math;
import 'dart:ui';

import 'package:clock/clock.dart';

import '../../canvas/domain/stroke.dart';
import '../../canvas/domain/stroke_points.dart';
import 'live_protocol.dart';

/// A stroke another member is drawing right now.
class RemoteLiveStroke {
  RemoteLiveStroke({
    required this.id,
    required this.authorId,
    required this.style,
  });

  final String id;
  final String authorId;
  final StrokeStyle style;

  /// Flat [x, y, ...] in logical units, as shown so far. The points that just
  /// arrived are added bit by bit ([LiveStrokeBook.advance]).
  final List<double> points = [];

  /// The points after [points] that are still to be shown.
  final List<double> _waiting = [];

  /// When all of [_waiting] should be shown.
  DateTime _showBy = clock.now();
  DateTime _shownAt = clock.now();

  /// Points up to the last one received, counted from the first of the stroke.
  int _received = 0;

  /// Some points in between never arrived; a straight line is there instead.
  bool get hasGap => _hasGap;
  bool _hasGap = false;

  /// When something about this stroke was heard last.
  DateTime get heardAt => _heardAt;
  DateTime _heardAt = clock.now();

  int get pointCount => points.length ~/ 2;

  Offset? get lastPoint =>
      points.length < 2 ? null : Offset(points[points.length - 2], points.last);

  void _show(int count) {
    points.addAll(_waiting.getRange(0, count * 2));
    _waiting.removeRange(0, count * 2);
  }
}

/// The strokes other members are drawing, in the order they started.
///
/// Every change is idempotent: a begin for a stroke that is already here,
/// or points that were received before, change nothing. A message repeats the
/// points of the one before. When still some are missing, a straight line
/// takes their place and the stroke goes on: what counts is the finished
/// stroke, which comes whole at the end.
class LiveStrokeBook {
  /// Most strokes in progress per member; a member's oldest one goes when
  /// they start another (two fingers can't draw more at once).
  static const int maxPerAuthor = 3;

  // A LinkedHashMap: iteration follows insertion, the arrival order.
  final Map<String, RemoteLiveStroke> _strokes = {};

  bool get isEmpty => _strokes.isEmpty;

  RemoteLiveStroke? operator [](String id) => _strokes[id];

  /// Strokes in progress, in arrival order.
  Iterable<RemoteLiveStroke> get strokes => _strokes.values;

  /// Returns true when the stroke is new.
  bool begin(String authorId, StrokeBeginMessage message) {
    if (_strokes.containsKey(message.id)) return false;
    final stroke = _add(authorId, message.id, message.style);
    if (message.points.isNotEmpty) {
      stroke.points.addAll(message.points);
      stroke._received = message.points.length ~/ 2;
    }
    return true;
  }

  RemoteLiveStroke _add(String authorId, String id, StrokeStyle style) {
    final mine = [
      for (final s in _strokes.values)
        if (s.authorId == authorId) s.id,
    ];
    for (var i = 0; i <= mine.length - maxPerAuthor; i++) {
      _strokes.remove(mine[i]);
    }
    return _strokes[id] = RemoteLiveStroke(
      id: id,
      authorId: authorId,
      style: style,
    );
  }

  /// Returns true when there are new points. They are shown over the time
  /// [over], or at once without it.
  bool addPoints(
    String authorId,
    StrokePointsMessage message, {
    Duration over = Duration.zero,
  }) {
    var stroke = _strokes[message.id];
    if (stroke == null) {
      final style = message.style;
      if (style == null) return false;
      stroke = _add(authorId, message.id, style)
        // Begun without us.
        .._received = message.index
        .._hasGap = message.index > 0;
    }
    if (stroke.authorId != authorId) return false;
    final now = clock.now();
    stroke._heardAt = now;
    final have = stroke._received;
    final skip = math.max(0, have - message.index) * 2;
    if (skip >= message.points.length) return false;
    final added = message.points.length - skip;
    if (stroke.points.length + stroke._waiting.length + added >
        LiveLimits.maxLivePointValues) {
      return false;
    }
    if (message.index > have) stroke._hasGap = true;
    stroke
      .._waiting.addAll(message.points.skip(skip))
      .._received = message.index + message.points.length ~/ 2
      .._showBy = now.add(over)
      .._shownAt = now;
    if (over == Duration.zero) {
      stroke._show(stroke._waiting.length ~/ 2);
    } else if (stroke.points.isEmpty) {
      stroke._show(1);
    }
    return true;
  }

  /// Whether points that arrived are still to be shown.
  bool get isBehind => _strokes.values.any((s) => s._waiting.isNotEmpty);

  /// Shows the points whose time has come. Returns the strokes that grew.
  List<RemoteLiveStroke> advance() {
    final now = clock.now();
    final grown = <RemoteLiveStroke>[];
    for (final stroke in _strokes.values) {
      final waiting = stroke._waiting.length ~/ 2;
      if (waiting == 0) continue;
      final all = stroke._showBy.difference(stroke._shownAt).inMicroseconds;
      final gone = now.difference(stroke._shownAt).inMicroseconds;
      final count = all <= 0 || gone >= all || gone < 0
          ? waiting
          : waiting * gone ~/ all;
      // Not even one yet: time goes on counting from the last one.
      if (count == 0) continue;
      stroke
        .._show(count)
        .._shownAt = now;
      grown.add(stroke);
    }
    return grown;
  }

  /// Something else was heard of what [authorId] is drawing.
  void heard(String authorId) {
    final now = clock.now();
    for (final stroke in _strokes.values) {
      if (stroke.authorId == authorId) stroke._heardAt = now;
    }
  }

  /// Finishes a stroke that ended without its finished form: returns the
  /// strokes its author is saving for it (prepared from the same points the
  /// same way), or null when the stroke is unknown or incomplete. Either way
  /// it is no longer in progress.
  List<Stroke>? end(String authorId, StrokeEndMessage message) {
    final stroke = _strokes[message.id];
    if (stroke == null || stroke.authorId != authorId) return null;
    _strokes.remove(message.id);
    if (stroke._hasGap || stroke._received != message.count) return null;

    var next = 1;
    var tooMany = false;
    final pieces = strokesFromPoints(
      id: stroke.id,
      tool: stroke.style.tool,
      color: stroke.style.color,
      width: stroke.style.width,
      points: [...stroke.points, ...stroke._waiting],
      brush: stroke.style.brush,
      newId: () {
        if (next < message.pieceIds.length) return message.pieceIds[next++];
        tooMany = true;
        return message.id;
      },
    );
    if (tooMany || pieces.length != message.pieceIds.length) return null;
    final order = message.paintOrder;
    return order == null
        ? pieces
        : [for (final piece in pieces) piece.withPaintOrder(order)];
  }

  /// Removes [ids] of [authorId]; returns true when any was here.
  bool remove(String authorId, Iterable<String> ids) {
    var removed = false;
    for (final id in ids) {
      final stroke = _strokes[id];
      if (stroke != null && stroke.authorId == authorId) {
        _strokes.remove(id);
        removed = true;
      }
    }
    return removed;
  }

  /// Removes the strokes [test] says yes to; returns true when any was here.
  bool removeWhere(bool Function(RemoteLiveStroke stroke) test) {
    final before = _strokes.length;
    _strokes.removeWhere((_, s) => test(s));
    return _strokes.length != before;
  }

  /// Removes every stroke of [authorId]; returns true when any was here.
  bool removeAuthor(String authorId) =>
      removeWhere((s) => s.authorId == authorId);

  /// Keeps only the strokes of [authorIds]; returns true when any went.
  bool retainAuthors(Set<String> authorIds) =>
      removeWhere((s) => !authorIds.contains(s.authorId));

  void clear() => _strokes.clear();
}
