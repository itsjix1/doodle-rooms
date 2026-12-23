import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';

import '../domain/live_protocol.dart';

class _Missing {
  _Missing(this.authorId, this.askAt);

  final String authorId;
  DateTime askAt;
  int asked = 0;
}

/// Strokes of other members that should be here and are not. Asks their
/// authors for them, a limited number of times and never many messages at
/// once, until they are here ([found]).
class LiveRepairs {
  LiveRepairs({
    required this.onAsk,
    required this.isMissing,
    required this.onGivenUp,
    math.Random? random,
  }) : _random = random ?? math.Random();

  /// Sends the question to [to].
  final void Function(String to, List<String> ids) onAsk;

  /// Whether the stroke is still not here.
  final bool Function(String authorId, String id) isMissing;

  /// The author did not answer.
  final void Function(String authorId, String id) onGivenUp;

  final math.Random _random;

  /// Before the first question the stroke may still be on its way; then the
  /// waits for the answer.
  static const Duration _first = Duration(milliseconds: 300);
  static const List<Duration> _waits = [
    Duration(milliseconds: 900),
    Duration(milliseconds: 900),
    Duration(milliseconds: 900),
    Duration(milliseconds: 900),
    Duration(milliseconds: 1300),
    Duration(milliseconds: 1800),
    Duration(milliseconds: 2500),
    Duration(seconds: 4),
    Duration(seconds: 7),
    Duration(seconds: 12),
  ];

  /// Shortest time between two questions of this device.
  static const Duration _pause = Duration(milliseconds: 500);

  static const int _idsPerQuestion = 100;
  static const int _most = 600;

  final Map<String, _Missing> _missing = {};
  Timer? _timer;
  DateTime? _askedAt;

  /// [authorId] has the stroke [id], and it is not here.
  void add(String authorId, String id) {
    if (_missing.containsKey(id) || _missing.length >= _most) return;
    // Not at the same moment as everybody else: the answer is for all.
    final wait = _first + Duration(milliseconds: _random.nextInt(200));
    _missing[id] = _Missing(authorId, clock.now().add(wait));
    _schedule();
  }

  void found(String id) => _missing.remove(id);

  /// Someone else asked for the same: the answer will reach this device too.
  void askedByOther(Iterable<String> ids) {
    final later = clock.now().add(const Duration(milliseconds: 700));
    for (final id in ids) {
      final missing = _missing[id];
      if (missing != null && missing.askAt.isBefore(later)) {
        missing.askAt = later;
      }
    }
    _schedule();
  }

  void forgetAuthor(String authorId) =>
      _missing.removeWhere((_, m) => m.authorId == authorId);

  void clear() {
    _missing.clear();
    _timer?.cancel();
    _timer = null;
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    DateTime? next;
    for (final m in _missing.values) {
      if (m.asked > _waits.length) continue;
      if (next == null || m.askAt.isBefore(next)) next = m.askAt;
    }
    if (next == null) return;
    final now = clock.now();
    var wait = next.difference(now);
    if (_askedAt case final at?) {
      final pause = _pause - now.difference(at);
      if (pause > wait && pause <= _pause) wait = pause;
    }
    _timer = Timer(wait.isNegative ? Duration.zero : wait, _ask);
  }

  void _ask() {
    _timer = null;
    final now = clock.now();
    String? author;
    final ids = <String>[];
    final givenUp = <(String, String)>[];
    _missing.removeWhere((id, m) => !isMissing(m.authorId, id));
    for (final MapEntry(key: id, value: m) in _missing.entries) {
      if (m.asked > _waits.length || m.askAt.isAfter(now)) continue;
      if (m.asked == _waits.length) {
        // Kept, so that it is not asked for again when it is named again.
        m.asked++;
        givenUp.add((m.authorId, id));
        continue;
      }
      author ??= m.authorId;
      if (m.authorId != author || ids.length == _idsPerQuestion) continue;
      ids.add(id);
      m.askAt = now.add(_waits[m.asked++]);
    }
    if (author != null && ids.isNotEmpty) {
      _askedAt = now;
      assert(ids.length <= LiveLimits.maxIdsPerMessage);
      onAsk(author, ids);
    }
    for (final (author, id) in givenUp) {
      onGivenUp(author, id);
    }
    _schedule();
  }
}
