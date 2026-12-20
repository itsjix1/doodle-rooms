import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/presentation/account_gate.dart';
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';

/// The four reactions with their counts. Tapping one gives it, tapping it
/// again takes it back.
class ReactionBar extends ConsumerStatefulWidget {
  const ReactionBar({super.key, required this.post});

  final Post post;

  @override
  ConsumerState<ReactionBar> createState() => _ReactionBarState();
}

class _ReactionBarState extends ConsumerState<ReactionBar> {
  /// Being saved: a second tap has to wait for the first.
  final Set<PostReaction> _saving = {};

  Future<void> _toggle(PostReaction reaction) async {
    if (!_saving.add(reaction)) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref
        .read(communityActionsProvider)
        .react(
          widget.post.id,
          reaction,
          on: !widget.post.myReactions.contains(reaction),
        );
    _saving.remove(reaction);
    if (error != null) {
      showCommunityMessage(messenger, l10n.communityFailureMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        for (final reaction in PostReaction.values) ...[
          if (reaction != PostReaction.values.first) const SizedBox(width: 8),
          Expanded(
            child: _ReactionButton(
              reaction: reaction,
              name: l10n.reactionName(reaction),
              count: widget.post.count(reaction),
              selected: widget.post.myReactions.contains(reaction),
              style: textTheme,
              onTap: () => requireAccount(
                context,
                () => _toggle(reaction),
                returnTo: AppRoutes.community,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.reaction,
    required this.name,
    required this.count,
    required this.selected,
    required this.style,
    required this.onTap,
  });

  final PostReaction reaction;
  final String name;
  final int count;
  final bool selected;
  final TextTheme style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    toggled: selected,
    label: '$name, $count',
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: selected ? AppColors.pink : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.smAll,
        side: BorderSide(
          color: selected ? AppColors.ink : AppColors.outline,
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouchTarget + 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${reaction.emoji} $count',
                    textDirection: TextDirection.ltr,
                    style: style.titleSmall,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(name, style: style.labelSmall),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
