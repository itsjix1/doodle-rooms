import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/progress.dart';

/// Localized text for levels, achievements and rewards.
extension ProgressMessages on AppLocalizations {
  /// The title someone wears, by its id: others only get the id. Null for no
  /// title, and for one of a newer version of the app.
  String? wornTitle(String? id) => switch (id) {
    'title_company' => titleCompany,
    'title_margins' => titleMargins,
    'title_star' => titleStar,
    'title_colours' => titleColours,
    'title_gallery' => titleGallery,
    'title_memories' => titleMemories,
    'title_team' => titleTeam,
    'title_ink' => titleInk,
    'title_weeks' => titleWeeks,
    _ => null,
  };

  /// The name of a frame, by its id: what a frame looks like is up to the app,
  /// so its name is too. Null for one of a newer version.
  String? frameName(String id) => switch (id) {
    'frame_pencil' => framePencil,
    'frame_dots' => frameDots,
    'frame_petals' => framePetals,
    'frame_sun' => frameSun,
    'frame_zigzag' => frameZigzag,
    'frame_scallop' => frameScallop,
    'frame_confetti' => frameConfetti,
    'frame_aurora' => frameAurora,
    'frame_bunting' => frameBunting,
    'frame_night' => frameNight,
    'frame_roses' => frameRoses,
    _ => null,
  };

  /// The name of a brush, by its id, like [frameName].
  String? brushName(String id) => switch (id) {
    'brush_dip' => brushDip,
    'brush_pencil' => brushPencil,
    'brush_dip_soft' => brushDipSoft,
    'brush_spray' => brushSpray,
    'brush_stars' => brushStars,
    _ => null,
  };

  String rewardName(Reward reward) =>
      frameName(reward.id) ?? brushName(reward.id) ?? textOf(reward.name);

  String textOf(Bilingual text) => text.of(localeName);

  /// What to do for a locked reward.
  String howToUnlock(Reward reward, Progress? progress) {
    if (reward.unlockLevel case final level?) return unlockAtLevel(level);
    final achievement = progress?.achievement(reward.achievementId);
    return achievement == null
        ? ''
        : unlockByAchievement(textOf(achievement.achievement.title));
  }
}

/// The symbol an achievement names in the catalog of the server.
IconData achievementIcon(String name) => switch (name) {
  'board' => Icons.gesture_rounded,
  'challenge' => Icons.emoji_events_rounded,
  'badge' => Icons.workspace_premium_rounded,
  'community' => Icons.public_rounded,
  'reaction' => Icons.favorite_rounded,
  'photo' => Icons.photo_library_rounded,
  'level' => Icons.trending_up_rounded,
  'event' => Icons.event_rounded,
  _ => Icons.star_rounded,
};
