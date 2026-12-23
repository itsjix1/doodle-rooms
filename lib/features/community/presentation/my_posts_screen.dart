import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../data/community_repository.dart';
import 'widgets/post_grid.dart';

/// Every post the user has a part in, also the ones under review, to show
/// their name on it, to withdraw it, or to give one they published a title.
class MyPostsScreen extends StatelessWidget {
  const MyPostsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TaskScaffold(
      title: l10n.communityMyPosts,
      body: PostGrid(
        list: PostList.mine,
        emptyTitle: l10n.communityMyPostsEmpty,
        emptyMessage: l10n.communityMyPostsEmptyMessage,
      ),
    );
  }
}
