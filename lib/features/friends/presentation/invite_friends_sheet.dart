import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../boards/application/boards_providers.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../challenge/presentation/challenge_widgets.dart'
    show showChallengeSheet;
import '../application/friends_providers.dart';
import '../domain/friends.dart';
import 'person_widgets.dart';

/// Opens the list of friends to invite to a private board.
Future<void> showInviteFriends(BuildContext context, String boardId) =>
    showChallengeSheet<void>(
      context,
      builder: (_) => InviteFriendsSheet(boardId: boardId),
    );

class InviteFriendsSheet extends ConsumerStatefulWidget {
  const InviteFriendsSheet({super.key, required this.boardId});

  final String boardId;

  @override
  ConsumerState<InviteFriendsSheet> createState() => _InviteFriendsSheetState();
}

class _InviteFriendsSheetState extends ConsumerState<InviteFriendsSheet> {
  /// The friend who is being invited.
  String? _busyUserId;
  BoardFailureException? _error;

  Future<void> _invite(Person friend) async {
    setState(() {
      _busyUserId = friend.userId;
      _error = null;
    });
    final error = await ref
        .read(friendActionsProvider)
        .invite(boardId: widget.boardId, userId: friend.userId);
    if (error?.failure == BoardFailure.alreadyMember) {
      ref.invalidate(boardRoomProvider(widget.boardId));
    }
    if (!mounted) return;
    setState(() {
      _busyUserId = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.mutedText);
    final state = ref.watch(friendsProvider);
    final friends = state.value?.friends;
    final invited =
        ref.watch(invitedToProvider(widget.boardId)).value ?? const {};
    final members = {
      ...?ref
          .watch(boardRoomProvider(widget.boardId))
          .value
          ?.members
          .map((m) => m.userId),
    };

    Widget trailing(Person friend) {
      if (friend.userId == _busyUserId) {
        return const Padding(
          padding: EdgeInsetsDirectional.only(end: 14),
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        );
      }
      final inRoom = members.contains(friend.userId);
      if (inRoom || invited.contains(friend.userId)) {
        return Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Text(
            inRoom ? l10n.inviteInRoom : l10n.inviteSent,
            style: textTheme.labelLarge?.copyWith(color: AppColors.teal),
          ),
        );
      }
      return OutlinedButton(
        onPressed: _busyUserId == null ? () => _invite(friend) : null,
        child: Text(l10n.inviteSend),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.inviteFriends, style: textTheme.titleLarge),
        ),
        const SizedBox(height: 6),
        Text(l10n.inviteSheetNote(kBoardInviteDays), style: muted),
        const SizedBox(height: 12),
        if (_error case final error?) ...[
          FormErrorBanner(message: l10n.boardFailureMessage(error.failure)),
          const SizedBox(height: 8),
        ],
        if (friends != null)
          if (friends.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                l10n.inviteNoFriends,
                style: muted,
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final friend in friends)
              PersonRow(
                key: ValueKey(friend.userId),
                person: friend,
                trailing: trailing(friend),
              )
        else if (state.hasError && !state.isLoading)
          Center(
            child: Column(
              children: [
                Text(l10n.friendsError),
                TextButton(
                  onPressed: () => ref.invalidate(friendsProvider),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}
