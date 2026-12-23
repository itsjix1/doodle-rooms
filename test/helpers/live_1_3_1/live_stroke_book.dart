// Part of the live side of version 1.3.1 as it was released, on the canvas of today.
// Tests use it to see that phones that were not updated and new ones still draw
// together. Do not change.

import 'dart:ui';

import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_points.dart';

import 'live_protocol.dart';

/// A stroke another member is drawing right now.
class RemoteLiveStroke {
  RemoteLiveStroke({
    required this.id,
    required this.authorId,
    required this.tool,
    required this.color,
    required this.width,
  });

  final String id;
  final String authorId;
  final StrokeTool tool;
  final Color color;
  final double width;

  /// Flat [x, y, ...] in logical units, as received so far.
  final List<double> points = [];

  int get pointCount => points.length ~/ 2;

  Offset? get lastPoint =>
      points.length < 2 ? null : Offset(points[points.length - 2], points.last);
}

/// The strokes other members are drawing, in the order they started.
///
/// Every change is idempotent: a begin for a stroke that is already here,
/// or points that were received before, change nothing. Points after a gap
/// are ignored until the missing ones arrive (a sender repeats a stroke
/// from its first point after reconnecting). A stroke that ends without
/// all its points is dropped; it shows up once it is saved.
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
    final mine = [
      for (final s in _strokes.values)
        if (s.authorId == authorId) s.id,
    ];
    for (var i = 0; i <= mine.length - maxPerAuthor; i++) {
      _strokes.remove(mine[i]);
    }
    _strokes[message.id] = RemoteLiveStroke(
      id: message.id,
      authorId: authorId,
      tool: message.tool,
      color: message.color,
      width: message.width,
    );
    return true;
  }

  /// Returns true when points were added.
  bool addPoints(String authorId, StrokePointsMessage message) {
    final stroke = _strokes[message.id];
    if (stroke == null || stroke.authorId != authorId) return false;
    final have = stroke.pointCount;
    // A gap: wait for the missing points.
    if (message.index > have) return false;
    final skip = (have - message.index) * 2;
    if (skip >= message.points.length) return false;
    final added = message.points.length - skip;
    if (stroke.points.length + added > LiveLimits.maxLivePointValues) {
      return false;
    }
    stroke.points.addAll(message.points.skip(skip));
    return true;
  }

  /// Finishes a stroke: returns the strokes its author is saving for it
  /// (prepared from the same points the same way), or null when the
  /// stroke is unknown or incomplete. Either way it is no longer in
  /// progress.
  List<Stroke>? end(String authorId, StrokeEndMessage message) {
    final stroke = _strokes[message.id];
    if (stroke == null || stroke.authorId != authorId) return null;
    _strokes.remove(message.id);
    if (stroke.pointCount != message.count) return null;

    var next = 1;
    var tooMany = false;
    final pieces = strokesFromPoints(
      id: stroke.id,
      tool: stroke.tool,
      color: stroke.color,
      width: stroke.width,
      points: stroke.points,
      newId: () {
        if (next < message.pieceIds.length) return message.pieceIds[next++];
        tooMany = true;
        return message.id;
      },
    );
    if (tooMany || pieces.length != message.pieceIds.length) return null;
    return pieces;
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

  /// Removes every stroke of [authorId]; returns true when any was here.
  bool removeAuthor(String authorId) {
    final before = _strokes.length;
    _strokes.removeWhere((_, s) => s.authorId == authorId);
    return _strokes.length != before;
  }

  /// Keeps only the strokes of [authorIds]; returns true when any went.
  bool retainAuthors(Set<String> authorIds) {
    final before = _strokes.length;
    _strokes.removeWhere((_, s) => !authorIds.contains(s.authorId));
    return _strokes.length != before;
  }

  void clear() => _strokes.clear();
}
