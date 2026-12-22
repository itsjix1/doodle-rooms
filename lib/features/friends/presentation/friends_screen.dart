import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/domain/auth_validators.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../progress/presentation/member_profile_sheet.dart';
import '../application/friends_providers.dart';
import '../domain/friends.dart';
import 'person_widgets.dart';

/// Friends, the requests and invites that wait for an answer, and blocked
/// people. Somebody is added by their exact username.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  /// One thing at a time.
  bool _busy = false;

  String _message(BoardFailureException error) =>
      AppLocalizations.of(context)
          .boardFailureMessage(error.failure, retryAfter: error.retryAfter);

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action], says what went wrong or else [done], and returns whether
  /// it worked.
  Future<bool> _run(
    Future<BoardFailureException?> Function(FriendActions actions) action, {
    String? done,
  }) async {
    setState(() => _busy = true);
    final error = await action(ref.read(friendActionsProvider));
    if (!mounted) return false;
    setState(() => _busy = false);
    if (error != null) {
      _say(_message(error));
    } else if (done != null) {
      _say(done);
    }
    return error == null;
  }

  Future<void> _join(BoardInvite invite) async {
    String? boardId;
    await _run((actions) async {
      final (:value, :error) = await actions.acceptInvite(invite.id);
      boardId = value?.id;
      return error;
    });
    if (boardId case final boardId? when mounted) {
      context.push(AppRoutes.boardPath(boardId)).ignore();
    }
  }

  Future<void> _remove(Person person) async {
    if (!await confirmRemoveFriend(context, person.displayName)) return;
    if (mounted) await _run((actions) => actions.remove(person.userId));
  }

  Future<void> _block(Person person) async {
    if (!await confirmBlock(context, person.displayName)) return;
    if (!mounted) return;
    await _run(
      (actions) => actions.block(person.userId),
      done: AppLocalizations.of(context).friendBlocked(person.displayName),
    );
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(friendsProvider)
      ..invalidate(boardInvitesProvider)
      ..invalidate(waitingCountProvider);
    try {
      await ref.read(friendsProvider.future);
    } on Object {
      // The screen shows it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(friendsProvider);
    // They have no error of their own: the friends come from the same place.
    final invites = ref.watch(boardInvitesProvider).value ?? const [];
    final list = state.value;

    return TaskScaffold(
      title: l10n.friendsTitle,
      body: RefreshIndicator(
        color: AppColors.ink,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const _AddFriend(),
            if (invites.isNotEmpty)
              _Section(
                title: l10n.friendSectionInvites,
                children: [
                  for (final invite in invites)
                    _InviteRow(
                      key: ValueKey(invite.id),
                      invite: invite,
                      onJoin: _busy ? null : () => _join(invite),
                      onDecline: _busy
                          ? null
                          : () => _run(
                              (actions) => actions.declineInvite(invite.id),
                            ),
                    ),
                ],
              ),
            if (list != null)
              ..._lists(l10n, list)
            else if (state.hasError && !state.isLoading)
              PlaceholderView(
                icon: Icons.cloud_off_rounded,
                title: l10n.friendsError,
                message: l10n.boardFailureMessage(boardFailureOf(state.error!)),
                footer: FilledButton(
                  onPressed: () => ref.invalidate(friendsProvider),
                  child: Text(l10n.retry),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _lists(AppLocalizations l10n, FriendList list) => [
    if (list.received.isNotEmpty)
      _Section(
        title: l10n.friendSectionReceived,
        children: [
          for (final (:id, :from) in list.received)
            Column(
              key: ValueKey(id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PersonRow(person: from),
                _Answers(
                  yes: l10n.friendAccept,
                  onYes: _busy
                      ? null
                      : () => _run(
                          (actions) => actions.answer(id, accept: true),
                          done: l10n.friendsNow,
                        ),
                  onNo: _busy
                      ? null
                      : () => _run(
                          (actions) => actions.answer(id, accept: false),
                        ),
                ),
              ],
            ),
        ],
      ),
    if (list.friends.isNotEmpty)
      _Section(
        title: l10n.friendsTitle,
        children: [
          for (final friend in list.friends)
            PersonRow(
              key: ValueKey(friend.userId),
              person: friend,
              onTap: () => showPersonProfile(context, friend),
              trailing: PopupMenuButton<VoidCallback>(
                enabled: !_busy,
                tooltip: l10n.friendMenuLabel(friend.displayName),
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _remove(friend),
                    child: Text(l10n.friendRemove),
                  ),
                  PopupMenuItem(
                    value: () => _block(friend),
                    child: Text(
                      l10n.friendBlock,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
        ],
      )
    else
      PlaceholderView(
        icon: Icons.group_outlined,
        title: l10n.friendsEmpty,
        message: l10n.friendsEmptyMessage,
      ),
    if (list.sent.isNotEmpty)
      _Section(
        title: l10n.friendSectionSent,
        children: [
          for (final request in list.sent)
            _NameRow(
              key: ValueKey(request.id),
              username: request.username,
              action: l10n.friendCancelRequest,
              onAction: _busy
                  ? null
                  : () => _run((actions) => actions.cancel(request.id)),
            ),
        ],
      ),
    if (list.blocked.isNotEmpty)
      _Section(
        title: l10n.friendSectionBlocked,
        children: [
          for (final user in list.blocked)
            _NameRow(
              key: ValueKey(user.userId),
              name: user.displayName,
              username: user.username,
              action: l10n.friendUnblock,
              onAction: _busy
                  ? null
                  : () => _run((actions) => actions.unblock(user.userId)),
            ),
        ],
      ),
  ];
}

/// The field for the username of a new friend.
class _AddFriend extends ConsumerStatefulWidget {
  const _AddFriend();

  @override
  ConsumerState<_AddFriend> createState() => _AddFriendState();
}

class _AddFriendState extends ConsumerState<_AddFriend> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final username = normalizeUsername(
      _controller.text.trim().replaceFirst('@', ''),
    );
    if (username.isEmpty) return;
    if (validateUsername(username) != null) {
      // Nobody can have such a name: asking would only use up the limit.
      setState(() => _error = l10n.friendErrorUnavailable);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final (:value, :error) = await ref
        .read(friendActionsProvider)
        .requestByUsername(username);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error == null
          ? null
          : l10n.boardFailureMessage(
              error.failure,
              retryAfter: error.retryAfter,
            );
    });
    if (error != null) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            value ?? false ? l10n.friendsNow : l10n.friendRequestSent,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.friendAddLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          enabled: !_busy,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.send,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: l10n.friendAddHint,
            errorText: _error,
            errorMaxLines: 3,
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                : IconButton(
                    tooltip: l10n.friendAdd,
                    icon: const Icon(Icons.person_add_alt_rounded),
                    onPressed: _submit,
                  ),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 10),
        Material(
          color: AppColors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.mdAll,
            side: BorderSide(color: AppColors.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, color: AppColors.outline),
                child,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Yes, or no.
class _Answers extends StatelessWidget {
  const _Answers({required this.yes, required this.onYes, required this.onNo});

  final String yes;
  final VoidCallback? onYes;
  final VoidCallback? onNo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        FilledButton(onPressed: onYes, child: Text(yes)),
        TextButton(
          onPressed: onNo,
          child: Text(AppLocalizations.of(context).friendDecline),
        ),
      ],
    ),
  );
}

class _InviteRow extends StatelessWidget {
  const _InviteRow({
    super.key,
    required this.invite,
    required this.onJoin,
    required this.onDecline,
  });

  final BoardInvite invite;
  final VoidCallback? onJoin;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 14),
          leading: Icon(boardTypeIcon(invite.type), color: AppColors.ink),
          title: Text(
            invite.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(l10n.inviteFrom(invite.from.displayName)),
          trailing: PillLabel(
            text: l10n.boardSeats(invite.memberCount, invite.maxPlayers),
            icon: Icons.group_outlined,
            backgroundColor: AppColors.background,
          ),
        ),
        _Answers(yes: l10n.inviteJoin, onYes: onJoin, onNo: onDecline),
      ],
    );
  }
}

/// Somebody of whom only the name is known, with one thing to do.
class _NameRow extends StatelessWidget {
  const _NameRow({
    super.key,
    this.name,
    required this.username,
    required this.action,
    required this.onAction,
  });

  final String? name;
  final String username;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
      title: Align(
        alignment: AlignmentDirectional.centerStart,
        child: switch (name) {
          final name? => Text(
            name,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          null => UsernameText(username, style: style),
        },
      ),
      subtitle: name == null
          ? null
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: UsernameText(username),
            ),
      trailing: TextButton(onPressed: onAction, child: Text(action)),
    );
  }
}
