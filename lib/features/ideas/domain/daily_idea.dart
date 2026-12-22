import 'package:flutter/foundation.dart';

import '../../boards/domain/board.dart' show kBoardTitleMaxLength;
import '../../challenge/domain/challenge.dart' show PromptMood;
import '../../progress/domain/progress.dart' show Bilingual;

/// The idea of a day, the same for everyone. Also what a board was opened
/// with.
@immutable
class DailyIdea {
  const DailyIdea({required this.day, required this.text, this.mood});

  factory DailyIdea.fromJson(Map<String, dynamic> json) => DailyIdea(
    day: json['day'] as String,
    text: Bilingual(json['text_ar'] as String, json['text_en'] as String),
    mood: PromptMood.values.where((m) => m.name == json['mood']).firstOrNull,
  );

  /// The UTC day as the server writes it, `2026-12-22`. Only names the idea.
  final String day;
  final Bilingual text;
  final PromptMood? mood;

  /// A title for a board with this idea: its first words, as many as fit.
  String boardTitle(String languageCode) {
    final whole = text.of(languageCode).trim();
    // Code points, like char_length() in the database.
    if (whole.runes.length <= kBoardTitleMaxLength) return whole;
    final start = String.fromCharCodes(
      whole.runes.take(kBoardTitleMaxLength - 1),
    );
    final space = start.lastIndexOf(' ');
    final words = space > 0 ? start.substring(0, space) : start;
    return '${words.replaceFirst(RegExp(r'[\s،,.:;؛-]+$'), '')}…';
  }
}
