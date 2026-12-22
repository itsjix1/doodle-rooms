import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../boards/presentation/widgets/confirm_dialog.dart';
import '../../progress/presentation/widgets/progress_widgets.dart';
import '../application/friends_providers.dart';
import '../domain/friends.dart';

/// A username as it is written everywhere, also in Arabic: from the left.
class UsernameText extends StatelessWidget {
  const UsernameText(this.username, {super.key, this.style});

  final String username;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    '@$username',
    textDirection: TextDirection.ltr,
    overflow: TextOverflow.ellipsis,
    style:
        style ??
        Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.mutedText),
  );
}

/// Picture, name, title and username of somebody.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.person, this.trailing, this.onTap});

  final Person person;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
    onTap: onTap,
    leading: ExcludeSemantics(
      child: AvatarView(
        avatar: person.avatar,
        color: person.avatarColor,
        name: person.displayName,
        size: 44,
        frame: person.frame,
      ),
    ),
    title: Text(
      person.displayName,
      style: Theme.of(context).textTheme.titleSmall,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [WornTitle(person.title), UsernameText(person.username)],
    ),
    trailing: trailing,
  );
}

/// Asks before a friendship ends.
Future<bool> confirmRemoveFriend(BuildContext context, String name) {
  final l10n = AppLocalizations.of(context);
  return showConfirmDialog(
    context,
    title: l10n.friendRemoveTitle(name),
    message: l10n.friendRemoveMessage,
    confirmLabel: l10n.friendRemoveConfirm,
    destructive: true,
  );
}

/// Asks before somebody is blocked, and says what that does.
Future<bool> confirmBlock(BuildContext context, String name) {
  final l10n = AppLocalizations.of(context);
  return showConfirmDialog(
    context,
    title: l10n.friendBlockTitle(name),
    message: l10n.friendBlockMessage,
    confirmLabel: l10n.friendBlock,
    destructive: true,
  );
}

/// What this user can do about [person]: ask, answer, end it or block them.
/// Nothing for the user themselves, and as long as it is not known what they
/// are to each other.
class PersonActions extends ConsumerStatefulWidget {
  const PersonActions({super.key, required this.person, this.onGone});

  final Person person;

  /// They are no friend any more, or blocked.
  final VoidCallback? onGone;

  @override
  ConsumerState<PersonActions> createState() => _PersonActionsState();
}

class _PersonActionsState extends ConsumerState<PersonActions> {
  bool _busy = false;
  BoardFailureException? _error;

  Future<void> _run(
    Future<BoardFailureException?> Function(FriendActions actions) action, {
    Future<bool> Function()? confirm,
    bool leaves = false,
  }) async {
    if (confirm != null && !await confirm()) return;
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await action(ref.read(friendActionsProvider));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (leaves && error == null) widget.onGone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final list = ref.watch(friendsProvider).value;
    if (list == null || ref.watch(authUserIdProvider) == person.userId) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final userId = person.userId;
    final relation = list.relationTo(userId);

    Widget main(
      String label,
      IconData icon,
      Future<BoardFailureException?> Function(FriendActions actions) action,
    ) => FilledButton.icon(
      onPressed: _busy ? null : () => _run(action),
      icon: Icon(icon, size: 20),
      label: Text(label),
    );

    Widget other(
      String label,
      Future<BoardFailureException?> Function(FriendActions actions) action, {
      Future<bool> Function()? confirm,
      bool leaves = false,
      bool destructive = false,
    }) => TextButton(
      style: destructive
          ? TextButton.styleFrom(foregroundColor: AppColors.error)
          : null,
      onPressed: _busy
          ? null
          : () => _run(action, confirm: confirm, leaves: leaves),
      child: Text(label),
    );

    Widget note(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error case final error?) ...[
            FormErrorBanner(
              message: l10n.boardFailureMessage(
                error.failure,
                retryAfter: error.retryAfter,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ...switch (relation) {
            Relation.none => [
              main(
                l10n.friendAdd,
                Icons.person_add_alt_rounded,
                (actions) async => (await actions.request(userId)).error,
              ),
            ],
            Relation.sent => [note(l10n.friendSectionSent)],
            Relation.received => [
              main(
                l10n.friendAccept,
                Icons.check_rounded,
                (actions) =>
                    actions.answer(list.receivedFrom(userId)!.id, accept: true),
              ),
            ],
            Relation.friend => [note(l10n.friendIsFriend)],
            Relation.blocked => [
              main(
                l10n.friendUnblock,
                Icons.lock_open_rounded,
                (actions) => actions.unblock(userId),
              ),
            ],
          },
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              ...switch (relation) {
                Relation.sent => [
                  other(
                    l10n.friendCancelRequest,
                    (actions) => actions.cancel(list.sentTo(userId)!.id),
                  ),
                ],
                Relation.received => [
                  other(
                    l10n.friendDecline,
                    (actions) => actions.answer(
                      list.receivedFrom(userId)!.id,
                      accept: false,
                    ),
                  ),
                ],
                Relation.friend => [
                  other(
                    l10n.friendRemove,
                    (actions) => actions.remove(userId),
                    confirm: () =>
                        confirmRemoveFriend(context, person.displayName),
                    leaves: true,
                  ),
                ],
                Relation.none || Relation.blocked => const [],
              },
              if (relation != Relation.blocked)
                other(
                  l10n.friendBlock,
                  (actions) => actions.block(userId),
                  confirm: () => confirmBlock(context, person.displayName),
                  leaves: true,
                  destructive: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
