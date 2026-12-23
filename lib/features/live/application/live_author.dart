import 'package:clock/clock.dart';

/// What is known here about the finished strokes of one other member, and
/// about the way their messages come in.
class LiveAuthor {
  /// Most strokes remembered that are no longer in the drawing.
  static const int _mostStates = 4000;

  /// By stroke id, what the newest message about it said.
  final Map<String, ({int? stamp, bool removed, int? number})> _states = {};

  int? _highest;

  /// They were in the room and left. What still comes in from them may be a
  /// late message.
  bool isGone = false;

  /// Their app is newer than 1.3.1: it answers when it is asked for a stroke.
  bool readsNews = false;

  /// When they last drew or moved something.
  DateTime? activeAt;

  DateTime? _pointsAt;
  double _pointsEvery = 100000;

  /// Whether a message with [stamp] that brings the stroke [id] still counts:
  /// not when the stroke was taken back after it was sent.
  bool mayAdd(String id, int? stamp) {
    final state = _states[id];
    if (state == null || !state.removed) return true;
    final last = state.stamp;
    return stamp == null || last == null || stamp > last;
  }

  /// Whether a message with [stamp] that takes back the stroke [id] still
  /// counts: not when it was drawn again after that.
  bool mayRemove(String id, int? stamp) {
    final state = _states[id];
    if (state == null || state.removed) return true;
    final last = state.stamp;
    return stamp == null || last == null || stamp > last;
  }

  bool isRemoved(String id) => _states[id]?.removed ?? false;

  void added(String id, int? stamp, int? number) =>
      _remember(id, (stamp: stamp, removed: false, number: number));

  void removed(String id, int? stamp) =>
      _remember(id, (stamp: stamp, removed: true, number: null));

  void _remember(String id, ({int? stamp, bool removed, int? number}) state) {
    // The newest ones last.
    _states.remove(id);
    _states[id] = state;
  }

  /// Forgets the oldest strokes that are not in the drawing ([isHere]) once
  /// there are too many.
  void tidy(bool Function(String id) isHere) {
    if (_states.length <= _mostStates * 2) return;
    final old = [
      for (final id in _states.keys)
        if (!isHere(id)) id,
    ];
    if (old.length <= _mostStates) return;
    old.take(old.length - _mostStates ~/ 2).forEach(_states.remove);
  }

  /// The first of [here], their strokes in the order they are painted, that
  /// they drew after the one with [number]. Null when it goes on top.
  String? strokeAfter(int? number, Iterable<String> Function() here) {
    if (number == null) return null;
    final highest = _highest;
    if (highest == null || number > highest) {
      _highest = number;
      return null;
    }
    for (final id in here()) {
      final other = _states[id]?.number;
      if (other != null && other > number) return id;
    }
    return null;
  }

  /// Points came in. Returns the time to show them in: until about when the
  /// next ones will come.
  Duration pointsReceived() {
    final now = clock.now();
    if (_pointsAt case final last?) {
      final gap = now.difference(last).inMicroseconds;
      // Longer is a pause between strokes, or a finger that rested.
      if (gap > 20000 && gap < 900000) {
        _pointsEvery += (gap - _pointsEvery) * 0.3;
      }
    }
    _pointsAt = now;
    return Duration(microseconds: (_pointsEvery * 1.1).round());
  }

  /// Whether points of theirs say where the pen is.
  bool get sendsPoints {
    final last = _pointsAt;
    return last != null &&
        clock.now().difference(last).abs() < const Duration(milliseconds: 500);
  }
}
