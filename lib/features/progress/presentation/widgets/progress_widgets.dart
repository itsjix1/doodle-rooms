import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/progress_providers.dart';
import '../../domain/progress.dart';
import '../progress_messages.dart';

/// The title someone wears, in small letters under their name. Takes no space
/// without one.
class WornTitle extends StatelessWidget {
  const WornTitle(this.id, {super.key, this.textAlign});

  final String? id;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context).wornTitle(id);
    if (text == null) return const SizedBox.shrink();
    return Text(
      text,
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.teal, fontWeight: FontWeight.w600),
    );
  }
}

/// The level and a bar with the way to the next one.
class LevelBar extends StatelessWidget {
  const LevelBar({super.key, required this.level});

  final LevelInfo level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.progressLevel(level.level),
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.progressXp(level.xp, level.nextLevelXp),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(child: ProgressBar(value: level.fraction)),
          const SizedBox(height: 6),
          Text(
            l10n.progressXpMissing(level.missing, level.level + 1),
            style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    this.height = 10,
    this.color = AppColors.pink,
  });

  final double value;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: AppRadius.pillAll,
    child: LinearProgressIndicator(
      value: value,
      minHeight: height,
      color: color,
      backgroundColor: AppColors.outline,
    ),
  );
}

/// The symbol of an achievement in a circle; grey while it is locked.
class AchievementBadge extends StatelessWidget {
  const AchievementBadge({
    super.key,
    required this.icon,
    this.unlocked = true,
    this.size = 44,
  });

  final String icon;
  final bool unlocked;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: unlocked ? AppColors.mustard : AppColors.outline,
      shape: BoxShape.circle,
    ),
    child: Icon(
      achievementIcon(icon),
      size: size * 0.55,
      color: unlocked ? AppColors.ink : AppColors.mutedText,
    ),
  );
}

/// The achievements someone picked for their profile.
class ShowcaseRow extends StatelessWidget {
  const ShowcaseRow({super.key, required this.achievements});

  final List<Achievement> achievements;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final achievement in achievements)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                children: [
                  ExcludeSemantics(
                    child: AchievementBadge(icon: achievement.icon),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.textOf(achievement.title),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The user's level and what they show, on their own profile, with the ways to
/// the achievements and rewards.
class ProgressCard extends ConsumerWidget {
  const ProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(progressProvider);
    final progress = state.value;
    if (progress == null && !state.hasError) return const SizedBox.shrink();
    final shown = [
      for (final id in progress?.showcase ?? const <String>[])
        ?progress?.achievement(id)?.achievement,
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (progress != null)
            LevelBar(level: progress.level)
          else
            Row(
              children: [
                Expanded(child: Text(l10n.progressError)),
                TextButton(
                  onPressed: () => ref.invalidate(progressProvider),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          if (shown.isNotEmpty) ...[
            const SizedBox(height: 16),
            ShowcaseRow(achievements: shown),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _LinkButton(
                  icon: Icons.emoji_events_outlined,
                  label: l10n.achievementsTitle,
                  onPressed: () => context.push(AppRoutes.achievements),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LinkButton(
                  icon: Icons.redeem_rounded,
                  label: l10n.rewardsTitle,
                  onPressed: () => context.push(AppRoutes.rewards),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1),
          ),
        ),
      ],
    ),
  );
}
