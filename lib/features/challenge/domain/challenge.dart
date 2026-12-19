/// Rules and limits of challenge boards, shared with the database (see
/// `supabase/migrations/*_challenge_rounds.sql`).
library;

/// Minutes a round can take.
const List<int> kChallengeMinutes = [5, 10, 15];
const int kDefaultChallengeMinutes = 10;

/// Most rounds a board plays.
const int kMaxChallengeRounds = 20;

/// Most ideas to vote for in one round.
const int kMaxChallengeCandidates = 4;

/// Length of an own idea, in characters as the server counts them.
const int kIdeaMaxLength = 60;

/// A round needs this many members to start.
const int kMinChallengeMembers = 2;

/// How long after the end of a round the server still takes strokes.
const Duration kChallengeSaveGrace = Duration(seconds: 3);

/// More time can be voted for in the last part of a team round.
const Duration kExtensionWindow = Duration(minutes: 2);
const int kExtensionMinutes = 5;

T? _byName<T extends Enum>(List<T> values, Object? name) =>
    values.where((v) => v.name == name).firstOrNull;

enum ChallengeMode {
  /// Everyone draws the idea together, on one canvas.
  team,

  /// Everyone draws the idea alone, and sees the others' at the reveal.
  versus,
}

enum ChallengePhase { picking, drawing, reveal, done }

enum PromptMood {
  eerie('👻'),
  cozy('🍄'),
  nostalgic('🌧️'),
  twist('🎯');

  const PromptMood(this.emoji);

  final String emoji;
}

enum ChallengeBadge {
  creative('✨'),
  colors('🎨'),
  funny('😂'),
  closest('🎯');

  const ChallengeBadge(this.emoji);

  final String emoji;
}

/// The settings of a round.
class ChallengeOptions {
  const ChallengeOptions({
    this.mode = ChallengeMode.team,
    this.minutes = kDefaultChallengeMinutes,
  });

  final ChallengeMode mode;
  final int minutes;

  ChallengeOptions copyWith({ChallengeMode? mode, int? minutes}) =>
      ChallengeOptions(
        mode: mode ?? this.mode,
        minutes: minutes ?? this.minutes,
      );

  @override
  bool operator ==(Object other) =>
      other is ChallengeOptions &&
      other.mode == mode &&
      other.minutes == minutes;

  @override
  int get hashCode => Object.hash(mode, minutes);

  @override
  String toString() => 'ChallengeOptions(${mode.name}, $minutes min)';
}

/// An idea members can vote for: one of the app's, in both languages, or
/// one a member wrote.
class ChallengeCandidate {
  const ChallengeCandidate({
    required this.id,
    this.authorId,
    this.mood,
    this.textAr = '',
    this.textEn = '',
    this.ownText,
    this.votes = const {},
  });

  factory ChallengeCandidate.fromJson(Map<String, dynamic> json) =>
      ChallengeCandidate(
        id: json['id'] as String,
        authorId: json['author_id'] as String?,
        mood: _byName(PromptMood.values, json['mood']),
        textAr: json['text_ar'] as String? ?? '',
        textEn: json['text_en'] as String? ?? '',
        ownText: json['own_text'] as String?,
        votes: _ids(json['votes']),
      );

  final String id;

  /// Who added it. Null for the card a round starts with, or when that
  /// member deleted their account.
  final String? authorId;

  /// Null for an own idea.
  final PromptMood? mood;
  final String textAr;
  final String textEn;
  final String? ownText;

  /// User ids of the members who voted for it.
  final Set<String> votes;

  bool get isOwnIdea => ownText != null;

  String text(String languageCode) =>
      ownText ?? (languageCode == 'ar' ? textAr : textEn);
}

class GivenBadge {
  const GivenBadge(this.badge, this.giverId);

  final ChallengeBadge badge;

  /// Null when they deleted their account.
  final String? giverId;
}

/// One member's drawing in a versus round.
class ChallengeDrawing {
  const ChallengeDrawing({
    required this.id,
    required this.authorId,
    this.badges = const [],
  });

  factory ChallengeDrawing.fromJson(Map<String, dynamic> json) =>
      ChallengeDrawing(
        id: json['id'] as String,
        authorId: json['author_id'] as String?,
        badges: [
          for (final raw in json['badges'] as List<dynamic>? ?? const [])
            if (_byName(ChallengeBadge.values, (raw as Map)['badge'])
                case final badge?)
              GivenBadge(badge, raw['giver_id'] as String?),
        ],
      );

  final String id;

  /// Null when they deleted their account.
  final String? authorId;
  final List<GivenBadge> badges;

  int count(ChallengeBadge badge) =>
      badges.where((b) => b.badge == badge).length;
}

/// One round of a challenge board, as the server sees it.
class ChallengeRound {
  const ChallengeRound({
    required this.id,
    required this.number,
    required this.mode,
    required this.minutes,
    required this.phase,
    required this.revision,
    this.candidateId,
    this.startedAt,
    this.endsAt,
    this.extended = false,
    this.candidates = const [],
    this.ready = const {},
    this.extensionVotes = const {},
    this.drawings = const [],
  });

  factory ChallengeRound.fromJson(Map<String, dynamic> json) => ChallengeRound(
    id: json['id'] as String,
    number: (json['number'] as num).toInt(),
    mode: ChallengeMode.values.byName(json['mode'] as String),
    minutes: (json['minutes'] as num).toInt(),
    phase: ChallengePhase.values.byName(json['phase'] as String),
    revision: (json['revision'] as num).toInt(),
    candidateId: json['candidate_id'] as String?,
    startedAt: _time(json['started_at']),
    endsAt: _time(json['ends_at']),
    extended: json['extended'] as bool? ?? false,
    candidates: [
      for (final raw in json['candidates'] as List<dynamic>? ?? const [])
        ChallengeCandidate.fromJson(Map<String, dynamic>.from(raw as Map)),
    ],
    ready: _ids(json['ready']),
    extensionVotes: _ids(json['extension_votes']),
    drawings: [
      for (final raw in json['drawings'] as List<dynamic>? ?? const [])
        ChallengeDrawing.fromJson(Map<String, dynamic>.from(raw as Map)),
    ],
  );

  final String id;

  /// 1 for the board's first round.
  final int number;
  final ChallengeMode mode;
  final int minutes;
  final ChallengePhase phase;

  /// Grows with every change of the round.
  final int revision;

  /// The idea that is (or was) drawn; null while picking.
  final String? candidateId;
  final DateTime? startedAt;
  final DateTime? endsAt;

  /// The extra minutes were already used.
  final bool extended;

  /// In the order they were added.
  final List<ChallengeCandidate> candidates;

  /// User ids of the members who are ready.
  final Set<String> ready;

  /// User ids of the members who want more time.
  final Set<String> extensionVotes;

  /// Versus mode: who has drawn something, first one first.
  final List<ChallengeDrawing> drawings;

  bool get isVersus => mode == ChallengeMode.versus;
  ChallengeOptions get options =>
      ChallengeOptions(mode: mode, minutes: minutes);

  /// The idea that is drawn, or the one that would win right now.
  ChallengeCandidate? get prompt {
    if (candidateId case final id?) {
      return candidates.where((c) => c.id == id).firstOrNull;
    }
    ChallengeCandidate? best;
    for (final candidate in candidates) {
      // A tie goes to the idea that was added first.
      if (best == null || candidate.votes.length > best.votes.length) {
        best = candidate;
      }
    }
    return best;
  }

  /// Whether this is the same state as round [number] at [revision], or a
  /// later one.
  bool isAtLeast(int number, int revision) =>
      this.number > number ||
      (this.number == number && this.revision >= revision);

  /// Drawing id of [userId], if they drew in this versus round.
  ChallengeDrawing? drawingOf(String? userId) => userId == null
      ? null
      : drawings.where((d) => d.authorId == userId).firstOrNull;

  /// The drawing [userId] gave [badge] to.
  ChallengeDrawing? badgeFrom(String userId, ChallengeBadge badge) => drawings
      .where(
        (d) => d.badges.any((b) => b.badge == badge && b.giverId == userId),
      )
      .firstOrNull;
}

/// The current round and the time on the server when it was read.
class ChallengeSnapshot {
  const ChallengeSnapshot({required this.serverNow, required this.round});

  factory ChallengeSnapshot.fromJson(Map<String, dynamic> json) =>
      ChallengeSnapshot(
        serverNow: DateTime.parse(json['server_now'] as String),
        round: switch (json['round']) {
          final Map<dynamic, dynamic> round => ChallengeRound.fromJson(
            Map<String, dynamic>.from(round),
          ),
          _ => null,
        },
      );

  final DateTime serverNow;

  /// Null on boards of other types.
  final ChallengeRound? round;
}

DateTime? _time(Object? value) =>
    value is String ? DateTime.parse(value) : null;

Set<String> _ids(Object? value) => {
  for (final id in value as List<dynamic>? ?? const []) id as String,
};

/// Text of an own idea as it is sent: one line, trimmed, without control
/// characters.
String normalizeIdea(String text) => text
    .replaceAll(RegExp('[\r\n\t\u2028\u2029]+'), ' ')
    .replaceAll(RegExp('[\u0000-\u001F\u007F-\u009F]'), '')
    .trim();
