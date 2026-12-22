import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/placeholder_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/presentation/board_messages.dart';
import '../../application/community_providers.dart';
import '../../data/community_repository.dart';
import '../../domain/post.dart';
import 'post_card.dart';

/// One list of posts in two columns (more on wide screens). Further pages
/// load before the end is reached; pulling down starts again.
class PostGrid extends ConsumerStatefulWidget {
  const PostGrid({
    super.key,
    required this.list,
    required this.emptyTitle,
    required this.emptyMessage,
    this.bottomPadding = 24,
    this.header,
    this.onRefresh,
  });

  final PostList list;
  final String emptyTitle;
  final String emptyMessage;
  final double bottomPadding;

  /// Above the posts; scrolls with them.
  final Widget? header;

  /// Called when the user pulls down, for what belongs to the [header].
  final VoidCallback? onRefresh;

  @override
  ConsumerState<PostGrid> createState() => _PostGridState();
}

class _PostGridState extends ConsumerState<PostGrid>
    with AutomaticKeepAliveClientMixin {
  /// How far before the end the next page is asked for.
  static const double _ahead = 800;

  @override
  bool get wantKeepAlive => true;

  Future<void> _refresh() async {
    final provider = postListProvider(widget.list);
    widget.onRefresh?.call();
    ref.invalidate(provider);
    try {
      await ref.read(provider.future);
    } on Object {
      // The list shows it.
    }
  }

  void _maybeLoadMore(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical || metrics.extentAfter > _ahead) return;
    final loaded = ref.read(postListProvider(widget.list)).value;
    // After an error the user asks for it again.
    if (loaded == null || loaded.moreFailed) return;
    ref.read(postListProvider(widget.list).notifier).loadMore();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context);
    final posts = ref.watch(postListProvider(widget.list));
    final book = ref.watch(postBookProvider);

    final List<Widget> slivers;
    if (posts.value case final loaded?) {
      final mine = widget.list == PostList.mine;
      final shown = [
        for (final id in loaded.ids)
          if (book[id] case final post?
              when mine ? post.status != PostStatus.withdrawn : post.isInFeed)
            post,
      ];
      slivers = shown.isEmpty && !loaded.hasMore
          ? [
              SliverFillRemaining(
                hasScrollBody: false,
                child: PlaceholderView(
                  icon: Icons.palette_outlined,
                  title: widget.emptyTitle,
                  message: widget.emptyMessage,
                  accentColor: AppColors.mustard,
                ),
              ),
            ]
          : [
              _grid(shown, mine: mine),
              if (loaded.hasMore)
                SliverToBoxAdapter(
                  child: Center(
                    child: loaded.moreFailed
                        ? TextButton(
                            onPressed: () => ref
                                .read(postListProvider(widget.list).notifier)
                                .loadMore(),
                            child: Text(l10n.retry),
                          )
                        // Nothing turns while it is out of sight.
                        : SizedBox.square(
                            dimension: 56,
                            child: loaded.loadingMore
                                ? const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : null,
                          ),
                  ),
                ),
            ];
    } else if (posts.error case final error? when !posts.isLoading) {
      slivers = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: PlaceholderView(
            icon: Icons.cloud_off_rounded,
            title: l10n.communityError,
            message: l10n.boardFailureMessage(boardFailureOf(error)),
            footer: FilledButton(
              onPressed: () => ref.invalidate(postListProvider(widget.list)),
              child: Text(l10n.retry),
            ),
          ),
        ),
      ];
    } else {
      slivers = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: CircularProgressIndicator(
              semanticsLabel: l10n.communityLoading,
            ),
          ),
        ),
      ];
    }

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: _refresh,
      child: NotificationListener<ScrollMetricsNotification>(
        // The first page may not fill the screen.
        onNotification: (notification) {
          _maybeLoadMore(notification.metrics);
          return false;
        },
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) {
            _maybeLoadMore(notification.metrics);
            return false;
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (widget.header case final header?)
                SliverToBoxAdapter(child: header),
              ...slivers,
              SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding)),
            ],
          ),
        ),
      ),
    );
  }

  /// Rows rather than a grid: how tall a card is depends on the font size of
  /// the phone.
  Widget _grid(List<Post> posts, {required bool mine}) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    sliver: SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = math.max(
          2,
          (constraints.crossAxisExtent / 220).floor(),
        );
        return SliverList.builder(
          itemCount: (posts.length / columns).ceil(),
          itemBuilder: (context, row) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var column = 0; column < columns; column++) ...[
                  if (column > 0) const SizedBox(width: 12),
                  Expanded(
                    child: switch (posts.elementAtOrNull(
                      row * columns + column,
                    )) {
                      final post? => PostCard(
                        key: ValueKey(post.id),
                        post: post,
                        showStatus: mine,
                      ),
                      null => const SizedBox.shrink(),
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}
