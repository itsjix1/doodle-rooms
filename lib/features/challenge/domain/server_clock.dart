import 'dart:math' as math;

import 'package:clock/clock.dart';

/// The time on the server, whatever the clock of this device says, so that
/// every member sees the same countdown.
///
/// The server's time in an answer was read at some moment between sending the
/// request and getting the answer, so each answer says between which two
/// values the difference of the clocks must lie. Every further answer narrows
/// that down. An answer that contradicts the earlier ones means that the
/// device's clock was changed: then only the new one counts.
class ServerClock {
  Duration? _min;
  Duration? _max;

  /// Whether the server's time is known at all.
  bool get isSet => _min != null;

  /// How far the server is ahead of this device (half the request time off at
  /// most). Zero until [addSample].
  Duration get offset {
    final min = _min;
    final max = _max;
    return min == null || max == null ? Duration.zero : (min + max) ~/ 2;
  }

  DateTime now() => clock.now().add(offset);

  /// The answer to a request sent at [sentAt] and received at [receivedAt]
  /// (device time) said it is [serverNow].
  void addSample({
    required DateTime serverNow,
    required DateTime sentAt,
    required DateTime receivedAt,
  }) {
    if (receivedAt.isBefore(sentAt)) return; // The clock jumped in between.
    final min = serverNow.difference(receivedAt);
    final max = serverNow.difference(sentAt);
    final oldMin = _min;
    final oldMax = _max;
    if (oldMin == null || oldMax == null || min > oldMax || max < oldMin) {
      _min = min;
      _max = max;
      return;
    }
    _min = Duration(
      microseconds: math.max(min.inMicroseconds, oldMin.inMicroseconds),
    );
    _max = Duration(
      microseconds: math.min(max.inMicroseconds, oldMax.inMicroseconds),
    );
  }
}
