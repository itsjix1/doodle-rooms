import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../avatar/domain/avatar.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../boards/presentation/widgets/confirm_dialog.dart';
import '../application/friend_search.dart';
import '../application/friends_providers.dart';
import '../domain/friends.dart';
import 'person_widgets.dart';

/// The field to search for people with.
class FriendSearchField extends ConsumerStatefulWidget {
  const FriendSearchField({super.key});

  @override
  ConsumerState<FriendSearchField> createState() => _FriendSearchFieldState();
}

class _FriendSearchFieldState extends ConsumerState<FriendSearchField> {
  static final _arabic = RegExp(r'[\u0600-\u06FF]');

  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    // For the button, and the direction of the text.
    setState(() {});
    ref.read(friendSearchProvider.notifier).type(text);
  }

  void _clear() {
    _controller.clear();
    _changed('');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = _controller.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.friendSearchLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          // A username is written from the left, also in Arabic, but starts
          // where the hint does.
          textDirection: text.isEmpty || _arabic.hasMatch(text)
              ? null
              : TextDirection.ltr,
          textAlign: Directionality.of(context) == TextDirection.rtl
              ? TextAlign.right
              : TextAlign.left,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          inputFormatters: [
            // And an "@" in front.
            LengthLimitingTextInputFormatter(kFriendSearchMaxLength + 1),
          ],
          onChanged: _changed,
          onSubmitted: (_) =>
              ref.read(friendSearchProvider.notifier).searchNow(),
          decoration: InputDecoration(
            hintText: l10n.friendSearchHint,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: text.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.friendSearchClear,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _clear,
                  ),
          ),
        ),
      ],
    );
  }
}

/// Who the search found, each with what can be done about them. Nothing is sent
/// before a button is tapped.
class FriendSearchResults extends ConsumerStatefulWidget {
  const FriendSearchResults({super.key});

  @override
  ConsumerState<FriendSearchResults> createState() =>
      _FriendSearchResultsState();
}

class _FriendSearchResultsState extends ConsumerState<FriendSearchResults> {
  /// Whose button was tapped. One thing at a time.
  String? _busy;

  /// Runs [action], which returns what they are to each other afterwards, or
  /// what went wrong.
  Future<void> _run(
    FoundUser user,
    Future<Outcome<Relation>> Function(FriendActions actions) action,
  ) async {
    setState(() => _busy = user.username);
    final (:value, :error) = await action(ref.read(friendActionsProvider));
    if (!mounted) return;
    setState(() => _busy = null);
    final search = ref.read(friendSearchProvider.notifier);
    if (value != null) {
      search.mark(user.username, value);
      return;
    }
    if (error == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            ).boardFailureMessage(error.failure, retryAfter: error.retryAfter),
          ),
        ),
      );
    // Something changed since they were found.
    if (const {
      BoardFailure.alreadyFriends,
      BoardFailure.requestNotFound,
      BoardFailure.userUnavailable,
      BoardFailure.userBlocked,
    }.contains(error.failure)) {
      await search.searchNow();
    }
  }

  Future<void> _add(FoundUser user) => _run(user, (actions) async {
    final (:value, :error) = await actions.requestByUsername(user.username);
    return (
      value: switch (value) {
        null => null,
        // They had asked, too.
        true => Relation.friend,
        false => Relation.sent,
      },
      error: error,
    );
  });

  Future<void> _accept(FoundUser user) => _run(user, (actions) async {
    final error = await actions.answer(user.requestId!, accept: true);
    return (value: error == null ? Relation.friend : null, error: error);
  });

  Future<void> _withdraw(FoundUser user) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.friendWithdrawTitle(
        // The username stays readable inside Arabic text.
        user.person?.displayName ?? '\u2066@${user.username}\u2069',
      ),
      message: l10n.friendWithdrawMessage,
      confirmLabel: l10n.friendWithdrawConfirm,
    );
    if (!confirmed || !mounted) return;
    await _run(user, (actions) async {
      final FriendList list;
      try {
        list = await ref.read(friendsProvider.future);
      } on Object catch (error) {
        return (
          value: null,
          error: BoardFailureException(boardFailureOf(error), error),
        );
      }
      final request = list.sent
          .where((r) => r.username == user.username)
          .firstOrNull;
      final error = request == null
          ? const BoardFailureException(BoardFailure.requestNotFound)
          : await actions.cancel(request.id);
      return (value: error == null ? Relation.none : null, error: error);
    });
  }

  Widget _button(AppLocalizations l10n, FoundUser user) {
    if (_busy == user.username) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 14),
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    VoidCallback? unlessBusy(Future<void> Function(FoundUser user) action) =>
        _busy == null ? () => action(user) : null;
    return switch (user.relation) {
      Relation.sent => OutlinedButton(
        onPressed: unlessBusy(_withdraw),
        child: Text(l10n.friendRequestSent),
      ),
      Relation.received => FilledButton(
        onPressed: unlessBusy(_accept),
        child: Text(l10n.friendAccept),
      ),
      Relation.friend => PillLabel(
        text: l10n.friendSearchFriend,
        backgroundColor: AppColors.pink.withValues(alpha: 0.25),
      ),
      // Blocked people are not found.
      Relation.none || Relation.blocked => FilledButton(
        onPressed: unlessBusy(_add),
        child: Text(l10n.friendSearchAdd),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final search = ref.watch(friendSearchProvider);
    final results = search.results;
    final error = search.error;
    final limited = error?.failure == BoardFailure.tooManySearches;

    if (error != null && !limited) {
      return PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.friendSearchError,
        message: l10n.boardFailureMessage(error.failure),
        footer: FilledButton(
          onPressed: () => ref.read(friendSearchProvider.notifier).searchNow(),
          child: Text(l10n.retry),
        ),
      );
    }
    if (results == null && !limited) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Always as high, so that the results do not jump.
        SizedBox(
          height: 16,
          child: search.loading
              ? const Center(child: LinearProgressIndicator(minHeight: 3))
              : null,
        ),
        if (error != null) ...[
          FormErrorBanner(
            message: l10n.boardFailureMessage(
              error.failure,
              retryAfter: error.retryAfter,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (results != null && results.isNotEmpty)
          Material(
            color: AppColors.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadius.mdAll,
              side: BorderSide(color: AppColors.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, user) in results.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, color: AppColors.outline),
                  if (user.person case final person?)
                    PersonRow(
                      key: ValueKey(user.username),
                      person: person,
                      trailing: _button(l10n, user),
                    )
                  else
                    _UsernameRow(
                      key: ValueKey(user.username),
                      username: user.username,
                      trailing: _button(l10n, user),
                    ),
                ],
              ],
            ),
          )
        else if (results != null && !search.loading && !limited)
          PlaceholderView(
            icon: Icons.person_search_outlined,
            title: l10n.friendSearchEmpty,
            message: l10n.friendSearchEmptyMessage,
          ),
      ],
    );
  }
}

/// Somebody who does not want to be found by their name: their username, and a
/// circle that is the same for all of them.
class _UsernameRow extends StatelessWidget {
  const _UsernameRow({
    super.key,
    required this.username,
    required this.trailing,
  });

  final String username;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
    leading: const ExcludeSemantics(
      child: AvatarView(
        avatar: Avatar.none,
        color: AppColors.outline,
        name: '',
        size: 44,
      ),
    ),
    title: Align(
      alignment: AlignmentDirectional.centerStart,
      child: UsernameText(
        username,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ),
    trailing: trailing,
  );
}
