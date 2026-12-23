import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../canvas/domain/canvas_space.dart';
import '../../challenge/domain/challenge.dart' show PromptMood;
import '../../challenge/presentation/challenge_widgets.dart';
import '../../challenge/presentation/round_drawings.dart' show PaperDrawing;
import '../application/community_providers.dart';
import '../domain/post.dart';
import 'community_messages.dart';
import 'widgets/post_card.dart';
import 'widgets/credit_avatars.dart';
import 'widgets/post_credit_controls.dart';
import 'widgets/post_menu.dart';
import 'widgets/reaction_bar.dart';

/// Opens the drawing of a post that was loaded before.
Future<void> showPost(BuildContext context, String postId) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PostScreen(postId: postId),
      ),
    );

/// One post on the whole screen: the drawing to zoom into, its title, who drew
/// it, the reactions, and for its artists what they can do with it.
class PostScreen extends ConsumerWidget {
  const PostScreen({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final post = ref.watch(postBookProvider.select((book) => book[postId]));
    final gone = post == null || post.status == PostStatus.withdrawn;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.closeScreen,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: gone
            ? null
            : Text(
                l10n.postKindName(post.kind),
                overflow: TextOverflow.ellipsis,
              ),
        actions: [
          if (!gone && !post.isMine)
            PostMenu(
              post: post,
              onDismissed: () {
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: gone
            ? _Gone(
                message: post == null
                    ? l10n.communityErrorNotFound
                    : l10n.communityErrorWithdrawn,
              )
            : Column(
                children: [
                  Expanded(child: _Drawing(post: post)),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: _Details(post: post),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => PlaceholderView(
    icon: Icons.public_off_rounded,
    title: AppLocalizations.of(context).communityGone,
    message: message,
  );
}

class _Drawing extends ConsumerWidget {
  const _Drawing({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final strokes = ref.watch(postStrokesProvider(post.id));
    if (strokes.value case final strokes?) {
      return InteractiveViewer(
        maxScale: CanvasSpace.maxZoom,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Semantics(
              image: true,
              label: l10n.communityPostLabel(
                l10n.postKindName(post.kind),
                l10n.artistsOf(post),
              ),
              child: PaperDrawing(strokes: strokes),
            ),
          ),
        ),
      );
    }
    if (strokes.error case final error? when !strokes.isLoading) {
      final failure = boardFailureOf(error);
      if (failure == BoardFailure.postNotFound) {
        return _Gone(message: l10n.communityErrorNotFound);
      }
      return PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.communityError,
        message: l10n.boardFailureMessage(failure),
        footer: FilledButton(
          onPressed: () => ref.invalidate(postStrokesProvider(post.id)),
          child: Text(l10n.retry),
        ),
      );
    }
    return Center(
      child: CircularProgressIndicator(semanticsLabel: l10n.communityLoading),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final nameShown = post.nameShown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (post.title case final title?) ...[
          Text(title, textAlign: TextAlign.center, style: textTheme.titleLarge),
          const SizedBox(height: 4),
        ],
        if (post.idea case final idea?) ...[
          Text(
            idea.text(Localizations.localeOf(context).languageCode),
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          if (idea.mood case final PromptMood mood) ...[
            const SizedBox(height: 4),
            Text(
              '${l10n.moodName(mood)} ${mood.emoji}',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
          ],
          const SizedBox(height: 8),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Large enough for frames.
            CreditAvatars(post: post, size: 32),
            Flexible(
              child: Text(
                l10n.communityBy(l10n.artistsOf(post)),
                textAlign: TextAlign.center,
                style: textTheme.titleSmall,
              ),
            ),
          ],
        ),
        if (l10n.titlesOf(post) case final titles?)
          Text(
            titles,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppColors.teal),
          ),
        const SizedBox(height: 2),
        Text(
          l10n.boardActiveAgo(post.createdAt),
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
        ),
        const SizedBox(height: 12),
        if (post.status == PostStatus.published)
          ReactionBar(post: post)
        else
          Center(child: PostStatusPill(status: post.status)),
        if (nameShown != null) ...[
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.outline),
          PostCreditControls(
            postId: post.id,
            status: post.status,
            nameShown: nameShown,
          ),
        ],
      ],
    );
  }
}
