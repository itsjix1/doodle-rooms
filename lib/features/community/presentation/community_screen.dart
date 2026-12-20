import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../data/community_repository.dart';
import 'widgets/post_grid.dart';

/// What people published, newest first or the week's favourites. Open to
/// guests; reacting, hiding and reporting ask for an account.
class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final bottom = ShellScrollPadding.of(context);

    return SafeArea(
      bottom: false,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.communityScreenTitle,
                          style: textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    if (ref.watch(isSignedInProvider))
                      TextButton.icon(
                        onPressed: () => context.push(AppRoutes.myPosts),
                        icon: const Icon(Icons.collections_outlined, size: 20),
                        label: Text(l10n.communityMyPosts),
                      ),
                  ],
                ),
              ),
            ),
            TabBar(
              labelColor: AppColors.ink,
              unselectedLabelColor: AppColors.mutedText,
              indicatorColor: AppColors.pink,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: AppColors.outline,
              labelStyle: textTheme.titleSmall,
              unselectedLabelStyle: textTheme.titleSmall,
              labelPadding: const EdgeInsets.symmetric(horizontal: 8),
              tabs: [
                Tab(text: l10n.communityNewest),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l10n.communityTop),
                  ),
                ),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  PostGrid(
                    list: PostList.newest,
                    emptyTitle: l10n.communityEmptyNewest,
                    emptyMessage: l10n.communityEmptyNewestMessage,
                    bottomPadding: bottom,
                  ),
                  PostGrid(
                    list: PostList.top,
                    emptyTitle: l10n.communityEmptyTop,
                    emptyMessage: l10n.communityEmptyTopMessage,
                    bottomPadding: bottom,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
