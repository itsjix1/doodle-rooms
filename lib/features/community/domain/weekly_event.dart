import 'package:flutter/foundation.dart';

import '../../progress/domain/progress.dart' show Bilingual;

/// A week with a theme to draw, from Monday to Monday in UTC.
@immutable
class WeeklyEvent {
  const WeeklyEvent({
    required this.week,
    required this.theme,
    required this.startsAt,
    required this.endsAt,
  });

  factory WeeklyEvent.fromJson(Map<String, dynamic> json) => WeeklyEvent(
    week: json['week'] as String,
    theme: Bilingual(json['text_ar'] as String, json['text_en'] as String),
    startsAt: DateTime.parse(json['starts_at'] as String),
    endsAt: DateTime.parse(json['ends_at'] as String),
  );

  /// Its Monday as the server writes it, `2026-12-21`. Names the event.
  final String week;
  final Bilingual theme;
  final DateTime startsAt;
  final DateTime endsAt;

  /// How many weeks ago it ended, at least 1.
  int weeksAgo({DateTime? now}) {
    final passed = (now ?? DateTime.now()).difference(endsAt);
    return passed.inDays ~/ 7 + 1;
  }
}

/// The event of this week, and how far the clock of this device is off.
@immutable
class CurrentEvent {
  const CurrentEvent({required this.event, required this.clockOffset});

  /// Null when there is no event. [now] is the time of the device.
  static CurrentEvent? fromJson(
    Map<String, dynamic> json, {
    required DateTime now,
  }) => switch (json['event']) {
    final Map<dynamic, dynamic> event => CurrentEvent(
      event: WeeklyEvent.fromJson(Map<String, dynamic>.from(event)),
      clockOffset: DateTime.parse(json['server_now'] as String).difference(now),
    ),
    _ => null,
  };

  final WeeklyEvent event;
  final Duration clockOffset;

  /// Zero once it is over.
  Duration timeLeft({DateTime? now}) {
    final left = event.endsAt.difference(
      (now ?? DateTime.now()).add(clockOffset),
    );
    return left.isNegative ? Duration.zero : left;
  }

  bool isOver({DateTime? now}) => timeLeft(now: now) == Duration.zero;
}
