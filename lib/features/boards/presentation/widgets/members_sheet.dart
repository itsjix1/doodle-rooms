import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/widgets/pill_label.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../auth/presentation/widgets/form_error_banner.dart';
import '../../application/boards_providers.dart';
import '../../../progress/presentation/member_profile_sheet.dart';
import '../../../progress/presentation/widgets/progress_widgets.dart';
import '../../domain/board.dart';
import '../../domain/board_failure.dart';
import '../board_messages.dart';
import 'confirm_dialog.dart';
import 'member_avatar.dart';

/// Opens [MembersSheet] for the admins of [boardId]. [onRemoved] is called
/// with the user id after a member was removed.
Future<void> showMembersSheet(
  BuildContext context,
  String boardId, {
  required ValueChanged<String> onRemoved,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => MembersSheet(boardId: boardId, onRemoved: onRemoved),
  );
}

enum _MemberAction { promote, remove }

/// Members of a board with promote and remove actions, for admins.
class MembersSheet extends ConsumerStatefulWidget {
  const MembersSheet({
    super.key,
    required this.boardId,
    required this.onRemoved,
  });

  final String boardId;

  /// Called even when the sheet was closed while the request was running.
  final ValueChanged<String> onRemoved;

  @override
  ConsumerState<MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends ConsumerState<MembersSheet> {
  /// Member whose action is running.
  String? _busyUserId;
  BoardFailure? _failure;

  Future<void> _run(BoardMember member, _MemberAction action) async {
    final l10n = AppLocalizations.of(context);
    final name = member.displayName;
    // Removing the last one who did not agree to delete the board deletes it.
    final deletes =
        ref
            .read(boardDeletionProvider(widget.boardId))
            .value
            ?.waitsOnlyFor(
              member.userId,
              ref.read(boardRoomProvider(widget.boardId)).value?.members ??
                  const [],
            ) ??
        false;
    final confirmed = await switch (action) {
      _MemberAction.promote => showConfirmDialog(
        context,
        title: l10n.promoteConfirmTitle(name),
        message: l10n.promoteConfirmMessage,
        confirmLabel: l10n.promoteConfirm,
      ),
      _MemberAction.remove => showConfirmDialog(
        context,
        title: l10n.removeConfirmTitle(name),
        message: deletes
            ? l10n.removeMemberDeletesMessage(name)
            : l10n.removeConfirmMessage,
        confirmLabel: l10n.removeConfirm,
        destructive: true,
      ),
    };
    if (!confirmed || !mounted) return;

    setState(() {
      _busyUserId = member.userId;
      _failure = null;
    });
    final repository = ref.read(boardsRepositoryProvider);
    final onRemoved = widget.onRemoved;
    try {
      switch (action) {
        case _MemberAction.promote:
          await repository.promoteMember(
            boardId: widget.boardId,
            userId: member.userId,
          );
        case _MemberAction.remove:
          await repository.removeMember(
            boardId: widget.boardId,
            userId: member.userId,
          );
          onRemoved(member.userId);
      }
    } catch (error) {
      if (mounted) setState(() => _failure = boardFailureOf(error));
    } finally {
      // Reload either way: a failure often means the list is out of date.
      if (mounted) {
        ref.invalidate(boardRoomProvider(widget.boardId));
        ref.invalidate(myBoardsProvider);
        setState(() => _busyUserId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final userId = ref.watch(authUserIdProvider);
    final room = ref.watch(boardRoomProvider(widget.boardId)).value;
    final members = room?.members ?? const <BoardMember>[];

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Semantics(
                header: true,
                child: Text(l10n.membersTitle, style: textTheme.titleLarge),
              ),
            ),
            if (_failure != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: FormErrorBanner(
                  message: l10n.boardFailureMessage(_failure!),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                children: [
                  for (final member in members)
                    _MemberRow(
                      member: member,
                      isYou: member.userId == userId,
                      busy: member.userId == _busyUserId,
                      enabled: _busyUserId == null,
                      onAction: (action) => _run(member, action),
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

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.isYou,
    required this.busy,
    required this.enabled,
    required this.onAction,
  });

  final BoardMember member;
  final bool isYou;
  final bool busy;
  final bool enabled;
  final ValueChanged<_MemberAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = member.displayName;

    final Widget? trailing;
    if (busy) {
      trailing = const SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      );
    } else if (isYou) {
      trailing = null;
    } else {
      trailing = PopupMenuButton<_MemberAction>(
        enabled: enabled,
        tooltip: l10n.memberActionsLabel(name),
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: onAction,
        itemBuilder: (context) => [
          if (!member.isAdmin)
            PopupMenuItem(
              value: _MemberAction.promote,
              child: Text(l10n.promoteMember),
            ),
          PopupMenuItem(
            value: _MemberAction.remove,
            child: Text(
              l10n.removeMember,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ],
      );
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: MemberAvatar(
        member: member,
        size: 44,
        onTap: () => showMemberProfile(context, member),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              isYou ? l10n.memberYou(name) : name,
              style: textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (member.isAdmin) ...[
            const SizedBox(width: 8),
            PillLabel(
              text: l10n.adminBadge,
              backgroundColor: AppColors.mustard,
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WornTitle(member.title),
          Text(
            '@${member.username}',
            textDirection: TextDirection.ltr,
            style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
        ],
      ),
      trailing: trailing,
    );
  }
}
