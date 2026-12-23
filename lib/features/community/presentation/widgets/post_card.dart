import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/widgets/pill_label.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../canvas/domain/canvas_space.dart';
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';
import '../post_screen.dart';
import 'add_title_sheet.dart';
import 'credit_avatars.dart';
import 'post_menu.dart';

/// A post in a list: its picture, its title if it has one, who drew it and its
/// reactions. Tapping it opens the drawing.
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, this.showStatus = false});

  final Post post;

  /// Whether the post is in the community, for its artists. Its publisher can
  /// also give it a title there.
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final artists = l10n.artistsOf(post);
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.smAll,
        side: BorderSide(color: AppColors.outline, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            image: true,
            label: l10n.communityPostLabel(
              l10n.postKindName(post.kind),
              artists,
            ),
            excludeSemantics: true,
            child: InkWell(
              onTap: () => showPost(context, post.id),
              child: PostThumbnail(postId: post.id),
            ),
          ),
          const Divider(height: 1, color: AppColors.outline),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 0, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (post.title case final title?)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                      Row(
                        children: [
                          CreditAvatars(post: post, size: 20),
                          Expanded(
                            child: Text(
                              artists,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      if (l10n.titlesOf(post) case final titles?)
                        Text(
                          titles,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.teal,
                          ),
                        ),
                      const SizedBox(height: 2),
                      ReactionSummary(post: post),
                    ],
                  ),
                ),
                if (post.isMine)
                  const SizedBox(width: 10, height: 48)
                else
                  PostMenu(post: post),
              ],
            ),
          ),
          if (showStatus)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: PostStatusPill(status: post.status),
              ),
            ),
          if (showStatus && post.canAddTitle)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.teal),
              onPressed: () => AddTitleSheet.show(context, post.id),
              icon: const Icon(Icons.title_rounded, size: 20),
              label: Text(l10n.communityTitleAdd, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}

class PostStatusPill extends StatelessWidget {
  const PostStatusPill({super.key, required this.status});

  final PostStatus status;

  @override
  Widget build(BuildContext context) => PillLabel(
    text: AppLocalizations.of(context).postStatusName(status),
    backgroundColor: postStatusColor(status),
    foregroundColor: status == PostStatus.published
        ? AppColors.white
        : AppColors.ink,
  );
}

/// The reactions a post got, the most given first. They are given on its own
/// screen, where there is room for the buttons.
class ReactionSummary extends StatelessWidget {
  const ReactionSummary({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final total = post.reactions.values.fold(0, (sum, count) => sum + count);
    final given = [
      for (final reaction in PostReaction.values)
        if (post.count(reaction) > 0) reaction,
    ]..sort((a, b) => post.count(b).compareTo(post.count(a)));
    return Semantics(
      label: l10n.communityReactionsTotal(total),
      excludeSemantics: true,
      child: Text(
        total == 0
            ? l10n.postKindName(post.kind)
            : '${given.map((r) => r.emoji).join()} $total',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.mutedText),
      ),
    );
  }
}

/// The picture of a post on its paper.
class PostThumbnail extends ConsumerWidget {
  const PostThumbnail({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picture = ref.watch(postThumbnailProvider(postId));
    return AspectRatio(
      aspectRatio: CanvasSpace.width / CanvasSpace.height,
      child: ColoredBox(
        color: AppColors.white,
        child: switch (picture) {
          AsyncValue(value: final png?) => Image.memory(
            png,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const _NoPicture(),
          ),
          AsyncValue(hasError: true) => const _NoPicture(),
          _ => const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.outline,
              ),
            ),
          ),
        },
      ),
    );
  }
}

class _NoPicture extends StatelessWidget {
  const _NoPicture();

  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(Icons.image_not_supported_outlined, color: AppColors.mutedText),
  );
}
