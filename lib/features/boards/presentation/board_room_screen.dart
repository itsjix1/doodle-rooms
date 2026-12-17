import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/circle_icon_button.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../application/boards_providers.dart';
import '../domain/board.dart';
import '../domain/board_code.dart';
import '../domain/board_failure.dart';
import 'board_messages.dart';
import 'widgets/confirm_dialog.dart';
import 'widgets/member_avatar.dart';
import 'widgets/members_sheet.dart';

enum _RoomAction { members, leave }

/// A board's room. For now: its details, code, members and a placeholder
/// where the canvas will be.
class BoardRoomScreen extends ConsumerWidget {
  const BoardRoomScreen({super.key, required this.boardId});

  final String boardId;

  /// Back to wherever the room was opened from; home when it was opened
  /// directly (after creating a board, or from a link).
  void _close(BuildContext context) =>
      context.canPop() ? context.pop() : context.go(AppRoutes.home);

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.leaveBoardConfirmTitle,
      message: l10n.leaveBoardConfirmMessage,
      confirmLabel: l10n.leaveBoardConfirm,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(boardsRepositoryProvider).leaveBoard(boardId);
      ref.invalidate(myBoardsProvider);
      if (context.mounted) context.go(AppRoutes.home);
    } catch (error) {
      if (!context.mounted) return;
      _showMessage(context, l10n.boardFailureMessage(boardFailureOf(error)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final room = ref.watch(boardRoomProvider(boardId));
    final userId = ref.watch(authUserIdProvider);
    final data = room.value;
    final isAdmin = data?.roleOf(userId) == BoardRole.admin;

    return PopScope(
      // Opened without a page below (go): system back goes home instead of
      // leaving the app.
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(AppRoutes.home);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _close(context)),
          title: Text(data?.board.title ?? ''),
          actions: [
            if (data != null)
              PopupMenuButton<_RoomAction>(
                tooltip: l10n.roomMenuLabel,
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (action) => switch (action) {
                  _RoomAction.members => showMembersSheet(context, boardId),
                  _RoomAction.leave => _leave(context, ref),
                },
                itemBuilder: (context) => [
                  if (isAdmin)
                    PopupMenuItem(
                      value: _RoomAction.members,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.manage_accounts_outlined),
                        title: Text(l10n.manageMembers),
                      ),
                    ),
                  PopupMenuItem(
                    value: _RoomAction.leave,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.error,
                      ),
                      title: Text(
                        l10n.leaveBoard,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: switch (room) {
            AsyncValue(value: final BoardRoom room) => _RoomBody(
              room: room,
              userId: userId,
            ),
            AsyncValue(error: final Object error) => _RoomError(
              failure: boardFailureOf(error),
              onRetry: () => ref.invalidate(boardRoomProvider(boardId)),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _RoomError extends StatelessWidget {
  const _RoomError({required this.failure, required this.onRetry});

  final BoardFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gone =
        failure == BoardFailure.boardNotFound ||
        failure == BoardFailure.notAMember;

    return PlaceholderView(
      icon: gone ? Icons.door_back_door_outlined : Icons.cloud_off_rounded,
      title: l10n.roomLoadError,
      message: gone ? l10n.roomNotFound : l10n.boardFailureMessage(failure),
      accentColor: AppColors.lavender,
      footer: gone
          ? FilledButton(
              onPressed: () => context.go(AppRoutes.home),
              child: Text(l10n.backToHome),
            )
          : FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
    );
  }
}

class _RoomBody extends ConsumerWidget {
  const _RoomBody({required this.room, required this.userId});

  final BoardRoom room;
  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final board = room.board;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PillLabel(
              text: l10n.boardTypeName(board.type),
              icon: boardTypeIcon(board.type),
              backgroundColor: AppColors.lavender,
            ),
            PillLabel(
              text: l10n.visibilityName(board.visibility),
              icon: board.visibility == BoardVisibility.private
                  ? Icons.lock_outline_rounded
                  : Icons.public_rounded,
            ),
            PillLabel(
              text: l10n.boardSeats(room.members.length, board.maxPlayers),
              icon: Icons.group_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _CodeCard(board: board),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(l10n.membersTitle, style: textTheme.titleMedium),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final member in room.members)
              SizedBox(
                width: 68,
                child: Column(
                  children: [
                    MemberAvatar(member: member, size: 52),
                    const SizedBox(height: 6),
                    ExcludeSemantics(
                      child: Text(
                        member.userId == userId
                            ? l10n.memberYou(member.displayName)
                            : member.displayName,
                        style: textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const _CanvasPlaceholder(),
      ],
    );
  }
}

/// The board code with copy and share buttons.
class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.board});

  final Board board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final formatted = formatBoardCode(board.code);

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 12),
      decoration: const BoxDecoration(
        color: AppColors.mustard,
        borderRadius: AppRadius.lgAll,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.boardCodeLabel, style: textTheme.labelMedium),
                Text(
                  formatted,
                  textDirection: TextDirection.ltr,
                  style: textTheme.headlineSmall?.copyWith(letterSpacing: 3),
                ),
              ],
            ),
          ),
          CircleIconButton(
            icon: Icons.copy_rounded,
            semanticLabel: l10n.copyCode,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: board.code));
              if (context.mounted) _showMessage(context, l10n.codeCopied);
            },
          ),
          const SizedBox(width: 8),
          CircleIconButton(
            icon: Icons.ios_share_rounded,
            semanticLabel: l10n.shareBoard,
            backgroundColor: AppColors.ink,
            foregroundColor: AppColors.white,
            onPressed: () => ref.read(shareTextProvider)(
              l10n.boardShareText(board.title, formatted),
            ),
          ),
        ],
      ),
    );
  }
}

class _CanvasPlaceholder extends StatelessWidget {
  const _CanvasPlaceholder();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      constraints: const BoxConstraints(minHeight: 260),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.xlAll,
        border: Border.all(color: AppColors.outline, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: AppColors.pink,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.brush_rounded,
                size: 38,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.canvasComingSoon,
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.canvasComingSoonMessage,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
