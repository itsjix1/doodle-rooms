import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../avatar/domain/avatar.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../avatar/rendering/avatar_frames.dart';
import '../../canvas/presentation/brush_preview.dart';
import '../application/progress_providers.dart';
import '../domain/progress.dart';
import 'progress_messages.dart';
import 'widgets/progress_load_view.dart';

/// Frames and titles to wear, and the brushes. Locked ones are greyed out and
/// say how to unlock them.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key});

  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  static const double _avatarSize = 84;

  bool _saving = false;

  Future<void> _equip(RewardKind kind, String? id) async {
    if (_saving) return;
    setState(() => _saving = true);
    final failure = await ref.read(progressProvider.notifier).equip(kind, id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) showProgressFailure(context, failure);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).value;
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.mutedText);

    // As large as two columns on a narrow phone allow, with room for the frame.
    Widget avatar(String? frame) => SizedBox.square(
      dimension: _avatarSize * kAvatarFrameScale,
      child: Center(
        child: AvatarView(
          avatar: profile?.avatar ?? Avatar.none,
          color: profile?.avatarColor ?? AppColors.lavender,
          name: profile?.displayName ?? '',
          size: _avatarSize,
          frame: frame,
        ),
      ),
    );

    return TaskScaffold(
      title: l10n.rewardsTitle,
      body: ProgressLoadView(
        builder: (context, progress) {
          _RewardTile tile(Reward reward, {Widget? preview}) => _RewardTile(
            key: ValueKey(reward.id),
            preview: preview,
            name: l10n.rewardName(reward),
            locked: reward.unlocked ? null : l10n.howToUnlock(reward, progress),
            selected: progress.equipped(reward.kind) == reward.id,
            onTap: reward.unlocked && reward.kind != RewardKind.brush
                ? () => _equip(reward.kind, reward.id)
                : null,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(l10n.rewardsHint, style: muted),
              _Heading(l10n.rewardFrames),
              _TileGrid(
                children: [
                  _RewardTile(
                    preview: avatar(null),
                    name: l10n.rewardNoFrame,
                    selected: progress.frame == null,
                    onTap: () => _equip(RewardKind.frame, null),
                  ),
                  for (final reward in progress.rewardsOf(RewardKind.frame))
                    tile(reward, preview: avatar(reward.id)),
                ],
              ),
              _Heading(l10n.rewardTitles),
              _TileGrid(
                children: [
                  _RewardTile(
                    name: l10n.rewardNoTitle,
                    selected: progress.title == null,
                    onTap: () => _equip(RewardKind.title, null),
                  ),
                  for (final reward in progress.rewardsOf(RewardKind.title))
                    tile(reward),
                ],
              ),
              _Heading(l10n.brushesTitle),
              Text(l10n.rewardBrushesHint, style: muted),
              const SizedBox(height: 10),
              _TileGrid(
                children: [
                  for (final reward in progress.rewardsOf(RewardKind.brush))
                    tile(
                      reward,
                      preview: BrushPreview(
                        brush: reward.id,
                        size: const Size(84, 36),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Two or more equal columns; a row is as tall as its tallest tile, whatever
/// the font size.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = (constraints.maxWidth / 150).floor().clamp(2, 5);
      return Column(
        children: [
          for (var row = 0; row < children.length; row += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = row; i < row + columns; i++) ...[
                      if (i > row) const SizedBox(width: 10),
                      Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    super.key,
    this.preview,
    required this.name,
    required this.selected,
    required this.onTap,
    this.locked,
  });

  final Widget? preview;
  final String name;
  final bool selected;

  /// How to unlock it; null when it is unlocked.
  final String? locked;

  /// Null when it cannot be worn.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locked = this.locked;
    return Semantics(
      container: true,
      button: onTap != null ? true : null,
      selected: selected ? true : null,
      enabled: locked != null ? false : null,
      label: locked == null ? name : l10n.rewardLockedLabel(name, locked),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.smAll,
          side: BorderSide(
            color: selected ? AppColors.ink : AppColors.outline,
            width: selected ? 2.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (preview case final preview?) ...[
                  Opacity(opacity: locked == null ? 1 : 0.4, child: preview),
                  const SizedBox(height: 14),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (locked != null) ...[
                      const Icon(
                        Icons.lock_rounded,
                        size: 14,
                        color: AppColors.mutedText,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: textTheme.titleSmall?.copyWith(
                          color: locked == null ? null : AppColors.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
                if (locked != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    locked,
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
