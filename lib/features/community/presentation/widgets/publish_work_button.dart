import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../boards/application/boards_providers.dart';
import '../../../boards/domain/board_failure.dart';
import '../../../challenge/presentation/challenge_widgets.dart'
    show challengePrimaryStyle, showChallengeSheet;
import '../../../progress/presentation/progress_messages.dart';
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';
import 'post_credit_controls.dart';
import 'post_title_field.dart';
import 'rules_link.dart';

/// Publishes a finished work. Once it is published, says so and opens what
/// the user can still change about it.
class PublishWorkButton extends ConsumerWidget {
  const PublishWorkButton({
    super.key,
    required this.work,
    this.prominent = false,
  });

  final WorkRef work;

  /// The main button of the screen.
  final bool prominent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final posts = ref.watch(boardPostsProvider(work.boardId));
    // Unknown after an error: the server still refuses what cannot be
    // published, and says why.
    if (!posts.hasValue && !posts.hasError) {
      return const SizedBox(height: 48);
    }
    final post = ref.watch(publishedWorkProvider(work));

    if (post != null) {
      final nameShown = post.nameShown;
      return TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.teal,
          disabledForegroundColor: AppColors.mutedText,
        ),
        onPressed: nameShown == null || !post.status.canWithdraw
            ? null
            : () => showChallengeSheet<void>(
                context,
                builder: (_) => _ManageSheet(work: work),
              ),
        icon: Icon(
          post.status == PostStatus.published
              ? Icons.public_rounded
              : Icons.public_off_rounded,
          size: 20,
        ),
        label: Text(
          l10n.postStatusName(post.status),
          textAlign: TextAlign.center,
        ),
      );
    }

    final icon = const Icon(Icons.public_rounded, size: 20);
    final label = Text(l10n.communityPublish, textAlign: TextAlign.center);
    return prominent
        ? FilledButton.icon(
            style: challengePrimaryStyle(),
            onPressed: () => PublishSheet.show(context, work),
            icon: icon,
            label: label,
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => PublishSheet.show(context, work),
            child: label,
          );
  }
}

/// What publishing means, the title of the drawing, and the choices to show
/// one's own name and to take part in the event of the week. Closes once the
/// work is published: the button under it says so then.
class PublishSheet extends ConsumerStatefulWidget {
  const PublishSheet({super.key, required this.work});

  final WorkRef work;

  static Future<void> show(BuildContext context, WorkRef work) =>
      showChallengeSheet<void>(
        context,
        builder: (_) => PublishSheet(work: work),
      );

  @override
  ConsumerState<PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends ConsumerState<PublishSheet> {
  /// Starts with the title of the board. Only what is in it when the user
  /// publishes is sent.
  late final _title = TextEditingController(
    text: ref.read(boardRoomProvider(widget.work.boardId)).value?.board.title,
  );
  bool _showName = false;
  bool _inEvent = false;
  bool _busy = false;
  BoardFailureException? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final event = ref.read(currentEventProvider).value?.event;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(communityActionsProvider)
        .publish(
          widget.work,
          showName: _showName,
          eventWeek: _inEvent ? event?.week : null,
          title: normalizePostTitle(_title.text),
        );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      // There may be a new event now, which nobody chose.
      if (error.failure == BoardFailure.eventOver) _inEvent = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final event = ref.watch(currentEventProvider).value;
    final alone = widget.work.drawingId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.communityPublishTitle, style: textTheme.titleLarge),
        ),
        const SizedBox(height: 14),
        _Point(
          icon: Icons.visibility_outlined,
          text: l10n.communityPublishWhat,
        ),
        if (!alone)
          _Point(icon: Icons.group_outlined, text: l10n.communityPublishOthers),
        _Point(
          icon: Icons.undo_rounded,
          text: alone
              ? l10n.communityPublishWithdrawOwn
              : l10n.communityPublishWithdrawTeam,
        ),
        const SizedBox(height: 8),
        PostTitleField(
          controller: _title,
          note: l10n.communityTitleNote,
          enabled: !_busy,
        ),
        const SizedBox(height: 8),
        ShowNameSwitch(
          value: _showName,
          name: ref.watch(currentProfileProvider).value?.displayName,
          onChanged: _busy
              ? null
              : (value) => setState(() => _showName = value),
        ),
        if (event != null && !event.isOver())
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppColors.teal,
            title: Text(l10n.eventPublishSwitch),
            subtitle: Text(l10n.textOf(event.event.theme)),
            value: _inEvent,
            onChanged: _busy
                ? null
                : (value) => setState(() => _inEvent = value),
          ),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: RulesLink(),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          CommunityErrorText(error: error),
        ],
        const SizedBox(height: 12),
        FilledButton(
          style: challengePrimaryStyle(),
          onPressed: _busy ? null : _publish,
          child: Text(l10n.communityPublishConfirm),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: AppColors.teal),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}

class _ManageSheet extends ConsumerWidget {
  const _ManageSheet({required this.work});

  final WorkRef work;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final post = ref.watch(publishedWorkProvider(work));
    if (post == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            AppLocalizations.of(context).postStatusName(post.status),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        PostCreditControls(
          postId: post.id,
          status: post.status,
          nameShown: post.nameShown ?? false,
          onWithdrawn: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
