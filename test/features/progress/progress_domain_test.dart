import 'package:doodle_rooms/features/avatar/rendering/avatar_frames.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke_brush.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';
import 'package:doodle_rooms/features/progress/presentation/progress_messages.dart';
import 'package:doodle_rooms/l10n/app_localizations_ar.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_progress.dart';

void main() {
  final answers = serverProgressAnswers();
  Map<String, dynamic> part(String key) => answers[key] as Map<String, dynamic>;

  test('reads the answer of the server', () {
    final progress = Progress.fromJson(part('progress'));
    expect(progress.level.level, 3);
    expect(progress.level.xp, 205);
    expect(progress.level.missing, 55);
    expect(progress.level.fraction, closeTo((205 - 141) / (260 - 141), 1e-9));
    expect(progress.title, 'title_company');
    expect(progress.frame, isNull);
    expect(progress.showcase, ['boards_1']);
    expect(progress.newLevel, isNull);
    expect(progress.newAchievements, isEmpty);
    expect(progress.achievements, hasLength(19));
    expect(progress.unlockedCount, 3);
    expect(progress.rewards, hasLength(25));
    final ten = progress.achievement('boards_10')!;
    expect([ten.progress, ten.threshold, ten.unlocked], [4, 10, false]);

    final shown = ProfileShowcase.fromJson(part('showcase'));
    expect(shown.level.level, 3);
    expect(shown.achievements.single.id, 'boards_1');

    final member = BoardMember.fromJson(part('member'));
    expect(member.title, 'title_company');
    expect(member.frame, isNull);
  });

  test('the app knows every reward and symbol of the server', () {
    final progress = Progress.fromJson(part('progress'));
    for (final reward in progress.rewards) {
      switch (reward.kind) {
        case RewardKind.frame:
          expect(AvatarFrame.byId(reward.id), isNotNull, reason: reward.id);
          expect(AppLocalizationsAr().frameName(reward.id), reward.name.ar);
          expect(AppLocalizationsEn().frameName(reward.id), reward.name.en);
        case RewardKind.brush:
          expect(StrokeBrush.byId(reward.id), isNotNull, reason: reward.id);
          expect(parseBrushId(reward.id), reward.id);
        case RewardKind.title:
          // The same words as in the catalog.
          expect(AppLocalizationsAr().wornTitle(reward.id), reward.name.ar);
          expect(AppLocalizationsEn().wornTitle(reward.id), reward.name.en);
      }
    }
    expect(
      progress.rewardsOf(RewardKind.frame),
      hasLength(AvatarFrame.values.length),
    );
    expect(
      progress.rewardsOf(RewardKind.brush),
      hasLength(StrokeBrush.values.length),
    );
    for (final a in progress.achievements) {
      expect(achievementIcon(a.achievement.icon), isNot(Icons.star_rounded));
    }
  });

  test('ignores what a newer server may add', () {
    final json = part('progress');
    final progress = Progress.fromJson({
      ...json,
      'rewards': [
        ...json['rewards'] as List<dynamic>,
        {
          'id': 'sticker_x',
          'kind': 'sticker',
          'name_ar': 'x',
          'name_en': 'x',
          'unlocked': true,
        },
      ],
    });
    expect(progress.rewards, hasLength(25));
    expect(AvatarFrame.byId('frame_of_tomorrow'), isNull);
    expect(AppLocalizationsEn().wornTitle('title_of_tomorrow'), isNull);
    // One that the app has no name for has that of the server.
    const later = Reward(
      id: 'frame_of_tomorrow',
      kind: RewardKind.frame,
      name: Bilingual('غد', 'Tomorrow'),
      unlocked: true,
    );
    expect(AppLocalizationsEn().rewardName(later), 'Tomorrow');
  });

  test('a credit without a name has no frame and no title', () {
    const avatar = CreditAvatar(frame: 'frame_sun', title: 'title_ink');
    final shown = PostCredit.fromJson(const {
      'name': 'سارة',
      'avatar': 'key',
    }, (_) => avatar);
    expect([shown.frame, shown.title], ['frame_sun', 'title_ink']);
    final hidden = PostCredit.fromJson(const {
      'name': null,
      'avatar': 'key',
    }, (_) => avatar);
    expect([hidden.frame, hidden.title], [null, null]);
  });

  test('the profile reads what the user wears', () {
    expect(Profile.columns, contains('equipped_frame, equipped_title'));
    final profile = Profile.fromJson(const {
      'id': 'u',
      'username': 'sara',
      'display_name': 'Sara',
      'equipped_frame': 'frame_sun',
      'equipped_title': 'title_ink',
    });
    expect([profile.frame, profile.title], ['frame_sun', 'title_ink']);
  });
}
