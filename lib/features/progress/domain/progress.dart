import 'package:flutter/foundation.dart';

/// Most achievements on a profile; matches the database limit.
const int kMaxShowcase = 3;

/// A text of the server's catalogs in the languages of the app.
@immutable
class Bilingual {
  const Bilingual(this.ar, this.en);

  final String ar;
  final String en;

  String of(String languageCode) => languageCode == 'ar' ? ar : en;
}

/// A level and the way to the next one.
@immutable
class LevelInfo {
  const LevelInfo({
    required this.level,
    required this.xp,
    required this.levelXp,
    required this.nextLevelXp,
  });

  factory LevelInfo.fromJson(Map<String, dynamic> json) => LevelInfo(
    level: (json['level'] as num).toInt(),
    xp: (json['xp'] as num).toInt(),
    levelXp: (json['level_xp'] as num).toInt(),
    nextLevelXp: (json['next_level_xp'] as num).toInt(),
  );

  final int level;
  final int xp;

  /// The totals at which this level started and the next one starts.
  final int levelXp;
  final int nextLevelXp;

  int get missing => nextLevelXp - xp;

  /// How much of this level is done, from 0 to 1.
  double get fraction =>
      ((xp - levelXp) / (nextLevelXp - levelXp)).clamp(0.0, 1.0);
}

/// An achievement someone shows on their profile.
@immutable
class Achievement {
  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  factory Achievement.fromJson(Map<String, dynamic> json) => Achievement(
    id: json['id'] as String,
    title: Bilingual(json['title_ar'] as String, json['title_en'] as String),
    description: Bilingual(
      json['description_ar'] as String,
      json['description_en'] as String,
    ),
    icon: json['icon'] as String,
  );

  final String id;
  final Bilingual title;
  final Bilingual description;

  /// Names a symbol, see `achievementIcon`.
  final String icon;
}

/// How far this user is with an achievement.
@immutable
class AchievementProgress {
  const AchievementProgress({
    required this.achievement,
    required this.progress,
    required this.threshold,
    this.rewardId,
    this.unlockedAt,
    this.isNew = false,
  });

  factory AchievementProgress.fromJson(Map<String, dynamic> json) =>
      AchievementProgress(
        achievement: Achievement.fromJson(json),
        progress: (json['progress'] as num).toInt(),
        threshold: (json['threshold'] as num).toInt(),
        rewardId: json['reward_id'] as String?,
        unlockedAt: switch (json['unlocked_at']) {
          final String at => DateTime.parse(at),
          _ => null,
        },
        isNew: json['new'] as bool? ?? false,
      );

  final Achievement achievement;
  final int progress;
  final int threshold;
  final String? rewardId;
  final DateTime? unlockedAt;

  /// No device told the user about it yet.
  final bool isNew;

  String get id => achievement.id;
  bool get unlocked => unlockedAt != null;
}

enum RewardKind { frame, title, brush }

@immutable
class Reward {
  const Reward({
    required this.id,
    required this.kind,
    required this.name,
    required this.unlocked,
    this.unlockLevel,
    this.achievementId,
  });

  final String id;
  final RewardKind kind;
  final Bilingual name;
  final bool unlocked;

  /// What unlocks it: a level or an achievement.
  final int? unlockLevel;
  final String? achievementId;

  /// Null for a kind of a newer version.
  static Reward? tryParse(Map<String, dynamic> json) {
    final kind = RewardKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    if (kind == null) return null;
    return Reward(
      id: json['id'] as String,
      kind: kind,
      name: Bilingual(json['name_ar'] as String, json['name_en'] as String),
      unlocked: json['unlocked'] as bool,
      unlockLevel: (json['unlock_level'] as num?)?.toInt(),
      achievementId: json['achievement_id'] as String?,
    );
  }
}

List<Map<String, dynamic>> _maps(Object? list) => [
  for (final item in list as List<dynamic>? ?? const [])
    Map<String, dynamic>.from(item as Map),
];

/// The level, achievements and rewards of the signed-in user, as
/// `my_progress()` returns them.
@immutable
class Progress {
  const Progress({
    required this.level,
    this.frame,
    this.title,
    this.showcase = const [],
    this.newLevel,
    this.achievements = const [],
    this.rewards = const [],
  });

  factory Progress.fromJson(Map<String, dynamic> json) => Progress(
    level: LevelInfo.fromJson(json),
    frame: json['frame'] as String?,
    title: json['title'] as String?,
    showcase: [
      for (final id in json['showcase'] as List<dynamic>? ?? const [])
        id as String,
    ],
    newLevel: (json['new_level'] as num?)?.toInt(),
    achievements: [
      for (final item in _maps(json['achievements']))
        AchievementProgress.fromJson(item),
    ],
    rewards: [
      for (final item in _maps(json['rewards'])) ?Reward.tryParse(item),
    ],
  );

  final LevelInfo level;

  /// Ids of the rewards the user wears.
  final String? frame;
  final String? title;

  /// Ids of the achievements on their profile, in order.
  final List<String> showcase;

  /// The level, when no device told the user about it yet.
  final int? newLevel;
  final List<AchievementProgress> achievements;
  final List<Reward> rewards;

  List<AchievementProgress> get newAchievements => [
    for (final a in achievements)
      if (a.isNew) a,
  ];

  int get unlockedCount => achievements.where((a) => a.unlocked).length;

  AchievementProgress? achievement(String? id) =>
      achievements.where((a) => a.id == id).firstOrNull;

  Reward? reward(String? id) => rewards.where((r) => r.id == id).firstOrNull;

  List<Reward> rewardsOf(RewardKind kind) => [
    for (final r in rewards)
      if (r.kind == kind) r,
  ];

  /// What the user wears of [kind].
  String? equipped(RewardKind kind) => switch (kind) {
    RewardKind.frame => frame,
    RewardKind.title => title,
    RewardKind.brush => null,
  };

  Progress withEquipped(RewardKind kind, String? id) => _copy(
    frame: kind == RewardKind.frame ? id : frame,
    title: kind == RewardKind.title ? id : title,
  );

  Progress withShowcase(List<String> ids) =>
      _copy(frame: frame, title: title, showcase: ids);

  Progress _copy({
    required String? frame,
    required String? title,
    List<String>? showcase,
  }) => Progress(
    level: level,
    frame: frame,
    title: title,
    showcase: showcase ?? this.showcase,
    newLevel: newLevel,
    achievements: achievements,
    rewards: rewards,
  );
}

/// What members of a shared board see of someone.
@immutable
class ProfileShowcase {
  const ProfileShowcase({
    required this.level,
    this.frame,
    this.title,
    this.achievements = const [],
  });

  factory ProfileShowcase.fromJson(Map<String, dynamic> json) =>
      ProfileShowcase(
        level: LevelInfo.fromJson(json),
        frame: json['frame'] as String?,
        title: json['title'] as String?,
        achievements: [
          for (final item in _maps(json['achievements']))
            Achievement.fromJson(item),
        ],
      );

  final LevelInfo level;
  final String? frame;
  final String? title;
  final List<Achievement> achievements;
}
