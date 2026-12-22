import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../application/progress_providers.dart';
import '../domain/progress.dart';
import 'progress_messages.dart';
import 'widgets/progress_load_view.dart';
import 'widgets/progress_widgets.dart';

/// The user's level and every achievement with how far they are. Unlocked
/// ones can be pinned to the profile.
class AchievementsScreen extends ConsumerStatefulWidget {
  const AchievementsScreen({super.key});

  @override
  ConsumerState<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends ConsumerState<AchievementsScreen> {
  bool _saving = false;

  Future<void> _pin(String id, {required bool shown}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final failure = await ref
        .read(progressProvider.notifier)
        .setShown(id, shown: shown);
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) showProgressFailure(context, failure);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.mutedText);
    return TaskScaffold(
      title: l10n.achievementsTitle,
      body: ProgressLoadView(
        builder: (context, progress) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            LevelBar(level: progress.level),
            const SizedBox(height: 10),
            Text(l10n.progressHow, style: muted),
            const SizedBox(height: 20),
            Text(
              l10n.achievementsCount(
                progress.unlockedCount,
                progress.achievements.length,
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(l10n.showcaseHint(kMaxShowcase), style: muted),
            const SizedBox(height: 12),
            for (final item in progress.achievements)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AchievementTile(
                  key: ValueKey(item.id),
                  item: item,
                  reward: progress.reward(item.rewardId),
                  shown: progress.showcase.contains(item.id),
                  onPin: item.unlocked
                      ? (shown) => _pin(item.id, shown: shown)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({
    super.key,
    required this.item,
    required this.reward,
    required this.shown,
    required this.onPin,
  });

  final AchievementProgress item;
  final Reward? reward;

  /// On the profile.
  final bool shown;

  /// Null while it is locked.
  final ValueChanged<bool>? onPin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    final title = l10n.textOf(item.achievement.title);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 4, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.smAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AchievementBadge(
              icon: item.achievement.icon,
              unlocked: item.unlocked,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  Text(l10n.textOf(item.achievement.description), style: muted),
                  if (reward case final reward?)
                    Text(
                      l10n.achievementReward(l10n.textOf(reward.name)),
                      style: muted?.copyWith(color: AppColors.teal),
                    ),
                  const SizedBox(height: 6),
                  if (item.unlocked)
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.teal,
                        ),
                        const SizedBox(width: 4),
                        Text(l10n.achievementUnlocked, style: muted),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: ExcludeSemantics(
                            child: ProgressBar(
                              value: item.progress / item.threshold,
                              height: 6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          l10n.achievementProgress(
                            item.progress,
                            item.threshold,
                          ),
                          style: muted,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (onPin case final onPin?)
            IconButton(
              isSelected: shown,
              tooltip: shown
                  ? l10n.showcaseRemove(title)
                  : l10n.showcaseAdd(title),
              onPressed: () => onPin(!shown),
              icon: const Icon(
                Icons.push_pin_outlined,
                color: AppColors.mutedText,
              ),
              selectedIcon: const Icon(
                Icons.push_pin_rounded,
                color: AppColors.ink,
              ),
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }
}
