import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/presentation/board_messages.dart';
import '../application/community_providers.dart';
import '../domain/post.dart';
import 'community_messages.dart';
import 'post_screen.dart';
import 'widgets/post_card.dart';
import 'widgets/post_credit_controls.dart';

/// Works of the user that another member published, with what they can do
/// about it right there.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  /// New when this screen showed them. Opening it marks them as seen, which
  /// must not take the marks away while the user reads.
  final Set<int> _new = {};

  @override
  void initState() {
    super.initState();
    ref.listenManual(noticesProvider, (_, notices) {
      if (notices.isLoading || !notices.hasValue) return;
      final unseen = [
        for (final notice in notices.requireValue)
          if (!notice.seen) notice.id,
      ];
      if (unseen.isEmpty) return;
      _new.addAll(unseen);
      ref.read(noticesProvider.notifier).markSeen();
    });
    // There may be more than when the app last looked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(noticesProvider);
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(noticesProvider);
    try {
      await ref.read(noticesProvider.future);
    } on Object {
      // The screen shows it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final notices = ref.watch(noticesProvider);
    final book = ref.watch(postBookProvider);

    final Widget body;
    if (notices.value case final notices?) {
      body = notices.isEmpty
          ? _Filling(
              child: PlaceholderView(
                icon: Icons.notifications_none_rounded,
                title: l10n.inboxEmpty,
                message: l10n.inboxEmptyMessage,
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: notices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, index) {
                final notice = notices[index];
                return NoticeCard(
                  key: ValueKey(notice.id),
                  post: book[notice.post.id] ?? notice.post,
                  isNew: !notice.seen || _new.contains(notice.id),
                );
              },
            );
    } else if (notices.error case final error? when !notices.isLoading) {
      body = _Filling(
        child: PlaceholderView(
          icon: Icons.cloud_off_rounded,
          title: l10n.inboxError,
          message: l10n.boardFailureMessage(boardFailureOf(error)),
          footer: FilledButton(
            onPressed: () => ref.invalidate(noticesProvider),
            child: Text(l10n.retry),
          ),
        ),
      );
    } else {
      body = const _Filling(child: Center(child: CircularProgressIndicator()));
    }
    return TaskScaffold(
      title: l10n.notificationsLabel,
      body: RefreshIndicator(
        color: AppColors.ink,
        onRefresh: _refresh,
        child: body,
      ),
    );
  }
}

/// Fills the screen but can still be pulled down.
class _Filling extends StatelessWidget {
  const _Filling({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
  );
}

/// "Your board was published to the community."
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.post, required this.isNew});

  final Post post;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final withdrawn = post.status == PostStatus.withdrawn;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdAll,
        side: BorderSide(
          color: isNew ? AppColors.pink : AppColors.outline,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!withdrawn) ...[
                  Semantics(
                    button: true,
                    label: l10n.communityPostLabel(
                      l10n.postKindName(post.kind),
                      l10n.artistsOf(post),
                    ),
                    excludeSemantics: true,
                    child: Material(
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.smAll,
                        side: BorderSide(color: AppColors.outline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showPost(context, post.id),
                        child: SizedBox(
                          width: 72,
                          child: PostThumbnail(postId: post.id),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.inboxPublished, style: textTheme.titleSmall),
                      // None once it was withdrawn, like the drawing.
                      if (post.title case final title? when !withdrawn)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.postKindName(post.kind)} · '
                        '${l10n.boardActiveAgo(post.createdAt)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.mutedText,
                        ),
                      ),
                      if (isNew || post.status != PostStatus.published) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (isNew)
                              PillLabel(
                                text: l10n.inboxNew,
                                backgroundColor: AppColors.pink,
                              ),
                            if (post.status != PostStatus.published)
                              PostStatusPill(status: post.status),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (!withdrawn) ...[
              if (post.nameShown case final nameShown?)
                PostCreditControls(
                  postId: post.id,
                  status: post.status,
                  nameShown: nameShown,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
