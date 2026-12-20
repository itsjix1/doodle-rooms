import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/presentation/account_gate.dart';
import '../../../challenge/presentation/challenge_widgets.dart'
    show showChallengeSheet;
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';
import 'report_sheet.dart';

enum _PostAction { hide, report }

/// Hide or report a post someone else made. [onDismissed] is called when the
/// user will not see it any more.
class PostMenu extends ConsumerWidget {
  const PostMenu({super.key, required this.post, this.onDismissed});

  final Post post;
  final VoidCallback? onDismissed;

  Future<void> _hide(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(communityActionsProvider);
    final error = await actions.setHidden(post.id, hidden: true);
    if (error != null) {
      showCommunityMessage(messenger, l10n.communityFailureMessage(error));
      return;
    }
    onDismissed?.call();
    showCommunityMessage(
      messenger,
      l10n.communityHidden,
      action: SnackBarAction(
        label: l10n.undo,
        onPressed: () async {
          final error = await actions.setHidden(post.id, hidden: false);
          if (error == null) return;
          showCommunityMessage(messenger, l10n.communityFailureMessage(error));
        },
      ),
    );
  }

  Future<void> _report(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final thanks = AppLocalizations.of(context).communityReported;
    final dismissed = onDismissed;
    final sent = await showChallengeSheet<bool>(
      context,
      builder: (_) => ReportSheet(postId: post.id),
    );
    if (sent != true) return;
    dismissed?.call();
    showCommunityMessage(messenger, thanks);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    PopupMenuItem<_PostAction> item(
      _PostAction action,
      IconData icon,
      String text,
    ) => PopupMenuItem(
      value: action,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(text),
      ),
    );
    return PopupMenuButton<_PostAction>(
      tooltip: l10n.communityPostMenu,
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (action) => requireAccount(
        context,
        () => switch (action) {
          _PostAction.hide => _hide(context, ref),
          _PostAction.report => _report(context),
        },
        returnTo: AppRoutes.community,
      ),
      itemBuilder: (_) => [
        item(
          _PostAction.hide,
          Icons.visibility_off_outlined,
          l10n.communityHide,
        ),
        item(_PostAction.report, Icons.flag_outlined, l10n.communityReport),
      ],
    );
  }
}
