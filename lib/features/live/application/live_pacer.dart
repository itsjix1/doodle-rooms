import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';

/// What a [LivePacer] sends.
abstract interface class PacedSource {
  /// Whether something should go out before anything else (an undo, a vote,
  /// an item somebody let go of).
  bool get hasUrgent;

  /// Sends one urgent message.
  void sendUrgent();

  /// How long until something else may be sent; null when there is nothing.
  Duration? get due;

  /// Sends one message.
  void sendNext();
}

/// Keeps a room within the messages a second Realtime allows.
///
/// Realtime counts every message once when it is sent and once for each device
/// it is delivered to, for the whole project: 100 a second on the free plan. A
/// message in a room of n devices counts as n. Every device works out its own
/// share of [roomBudget] from who is connected and who is drawing, without
/// asking anyone. What does not fit waits here, where newer news can replace
/// it, instead of in the connection.
class LivePacer {
  LivePacer(this._source);

  /// Messages a second for a room, deliveries included. Lower than the 60 a
  /// room should stay under: the first moment of a stroke, answers, votes and
  /// the like come on top for a moment.
  static const int roomBudget = 48;

  /// Shortest time between two messages, however few devices there are.
  static const Duration fastest = Duration(milliseconds: 100);

  /// Messages that can go out at once after a pause.
  static const double _burst = 2;

  /// Urgent messages that may go out before their time. The others wait for
  /// that long afterwards.
  static const double _debt = 3;

  /// How much slower it starts after the connection was lost, and how long
  /// until it is back to normal.
  static const double _slowStart = 3;
  static const double _slowest = 12;
  static const Duration _recovery = Duration(seconds: 10);

  final PacedSource _source;

  int _devices = 1;
  int _drawing = 1;
  bool _running = false;
  double _tokens = _burst;
  DateTime _countedAt = clock.now();
  Timer? _timer;

  DateTime? _restartedAt;
  double _restartFactor = 1;

  /// How many devices are connected, and how many of them are drawing now
  /// (this one counted as if it were).
  void share({required int devices, required int drawing}) {
    _devices = math.max(1, devices);
    _drawing = math.max(1, drawing);
  }

  /// Time between two messages of this device now.
  Duration get interval {
    final share = Duration(
      microseconds: _devices * _drawing * 1000000 ~/ roomBudget,
    );
    final base = share > fastest ? share : fastest;
    return base * _slowness;
  }

  double get _slowness {
    final since = _restartedAt;
    if (since == null) return 1;
    final gone =
        clock.now().difference(since).inMicroseconds / _recovery.inMicroseconds;
    if (gone < 0 || gone >= 1) return 1;
    return _restartFactor + (1 - _restartFactor) * gone;
  }

  /// The channel is joined. With [again], it was lost before, maybe because of
  /// too many messages: slowly at first, and slower still when that keeps
  /// happening.
  void start({required bool again}) {
    final now = clock.now();
    if (again) {
      final last = _restartedAt;
      final soon =
          last != null && now.difference(last) < const Duration(minutes: 1);
      _restartFactor = soon
          ? math.min(_restartFactor * 2, _slowest)
          : _slowStart;
      _restartedAt = now;
    }
    _running = true;
    _tokens = again ? 1 : _burst;
    _countedAt = now;
    wake();
  }

  /// The channel is lost: nothing goes out until [start].
  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// There may be something new to send.
  void wake() {
    if (!_running) return;
    _timer?.cancel();
    _timer = null;
    _count();
    while (_running) {
      if (_source.hasUrgent && _tokens >= 1 - _debt) {
        _tokens--;
        _source.sendUrgent();
        continue;
      }
      final due = _source.hasUrgent ? Duration.zero : _source.due;
      if (due == null) return;
      if (due == Duration.zero && _tokens >= 1) {
        _tokens--;
        _source.sendNext();
        continue;
      }
      final missing = (_source.hasUrgent ? 1 - _debt : 1.0) - _tokens;
      // Never zero, or this would come back at the same moment for ever.
      final wait = Duration(
        microseconds:
            (interval.inMicroseconds * math.max(0, missing)).ceil() + 1,
      );
      _timer = Timer(wait > due ? wait : due, wake);
      return;
    }
  }

  void _count() {
    final now = clock.now();
    final gone = now.difference(_countedAt).inMicroseconds;
    _countedAt = now;
    // The clock of the phone was set back.
    if (gone <= 0) return;
    _tokens = math.min(_burst, _tokens + gone / interval.inMicroseconds);
  }
}
