import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../canvas/application/board_canvas_session.dart';
import '../../canvas/application/canvas_providers.dart';
import '../../canvas/presentation/canvas_tools.dart';
import '../../canvas/presentation/drawing_canvas.dart';
import '../../canvas/presentation/room_canvas_widgets.dart';
import '../application/boards_providers.dart';
import '../domain/board.dart';
import '../domain/board_code.dart';
import '../domain/board_failure.dart';
import 'board_messages.dart';
import 'widgets/confirm_dialog.dart';
import 'widgets/member_avatar.dart';
import 'widgets/members_sheet.dart';

enum _RoomAction { share, members, leave }

/// A board's room: the shared canvas with its tools, the members, and the
/// board code.
///
/// Strokes are saved with the Save button; until then they are kept as a
/// draft on the device. Leaving with unsaved strokes asks what to do with
/// them.
class BoardRoomScreen extends ConsumerStatefulWidget {
  const BoardRoomScreen({super.key, required this.boardId});

  final String boardId;

  @override
  ConsumerState<BoardRoomScreen> createState() => _BoardRoomScreenState();
}

class _BoardRoomScreenState extends ConsumerState<BoardRoomScreen> {
  /// Null only for a guest, whom the router never lets in.
  BoardCanvasSession? _session;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final userId = ref.read(authUserIdProvider);
    if (userId != null) {
      // Loads at the same time as the board itself.
      _session = BoardCanvasSession(
        boardId: widget.boardId,
        userId: userId,
        strokes: ref.read(strokesRepositoryProvider),
        drafts: ref.read(draftStoreProvider),
      )..load();
    }
    // The app may be killed in the background: write the draft first.
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) _session?.flushDraft();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _session?.dispose();
    super.dispose();
  }

  /// Back to wherever the room was opened from; home when it was opened
  /// directly (after creating a board, or from a link).
  void _close() =>
      context.canPop() ? context.pop() : context.go(AppRoutes.home);

  Future<void> _requestClose() async {
    final session = _session;
    if (session != null && session.hasUnsaved) {
      final choice = await showLeaveUnsavedDialog(context);
      if (!mounted || choice == null) return;
      switch (choice) {
        case LeaveUnsavedChoice.save:
          if (!await _save()) return;
        case LeaveUnsavedChoice.keepDraft:
          await session.flushDraft();
        case LeaveUnsavedChoice.discard:
          await session.discardUnsaved();
      }
      if (!mounted) return;
    }
    _close();
  }

  /// Saves the unsaved strokes; true when everything was saved.
  Future<bool> _save() async {
    final session = _session;
    if (session == null) return true;
    final l10n = AppLocalizations.of(context);
    final failure = await session.save();
    if (!mounted) return false;
    if (failure == null) {
      _showMessage(context, l10n.drawingSaved);
      return true;
    }
    _showMessage(
      context,
      failure == BoardFailure.network
          ? l10n.saveFailedOffline
          : l10n.boardFailureMessage(failure),
    );
    return false;
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.leaveBoardConfirmTitle,
      message: l10n.leaveBoardConfirmMessage,
      confirmLabel: l10n.leaveBoardConfirm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(boardsRepositoryProvider).leaveBoard(widget.boardId);
      // A draft for a board you left is of no use.
      await _session?.discardUnsaved();
      ref.invalidate(myBoardsProvider);
      if (mounted) context.go(AppRoutes.home);
    } catch (error) {
      if (!mounted) return;
      _showMessage(context, l10n.boardFailureMessage(boardFailureOf(error)));
    }
  }

  void _share(Board board) {
    final l10n = AppLocalizations.of(context);
    ref.read(shareTextProvider)(
      l10n.boardShareText(board.title, formatBoardCode(board.code)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final room = ref.watch(boardRoomProvider(widget.boardId));
    final userId = ref.watch(authUserIdProvider);
    final data = room.value;
    final isAdmin = data?.roleOf(userId) == BoardRole.admin;
    final session = _session;

    return ListenableBuilder(
      listenable: session ?? const _NoChanges(),
      builder: (context, _) {
        final hasUnsaved = session?.hasUnsaved ?? false;
        return PopScope(
          // Unsaved strokes: ask first. Opened without a page below (go):
          // system back goes home instead of leaving the app.
          canPop: !hasUnsaved && context.canPop(),
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            hasUnsaved ? _requestClose() : context.go(AppRoutes.home);
          },
          child: Scaffold(
            appBar: AppBar(
              toolbarHeight: 64,
              leading: BackButton(onPressed: _requestClose),
              // Next to the back button, so a long title gives way to the
              // save button instead of running under it.
              centerTitle: false,
              titleSpacing: 0,
              title: data == null ? null : _RoomTitle(board: data.board),
              actions: [
                if (data != null && session != null)
                  SaveDrawingButton(
                    unsavedCount: session.unsavedCount,
                    saving: session.isSaving,
                    onPressed: _save,
                  ),
                if (data != null)
                  PopupMenuButton<_RoomAction>(
                    tooltip: l10n.roomMenuLabel,
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (action) => switch (action) {
                      _RoomAction.share => _share(data.board),
                      _RoomAction.members => showMembersSheet(
                        context,
                        widget.boardId,
                      ),
                      _RoomAction.leave => _leave(),
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _RoomAction.share,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.ios_share_rounded),
                          title: Text(l10n.shareBoard),
                        ),
                      ),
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
              top: false,
              child: switch (room) {
                AsyncValue(value: final BoardRoom room) when session != null =>
                  _RoomBody(room: room, session: session),
                AsyncValue(error: final Object error) => _RoomError(
                  failure: boardFailureOf(error),
                  onRetry: () =>
                      ref.invalidate(boardRoomProvider(widget.boardId)),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ),
        );
      },
    );
  }
}

/// A listenable that never fires, for the guest case without a session.
class _NoChanges implements Listenable {
  const _NoChanges();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Board title with the code chip under it.
class _RoomTitle extends StatelessWidget {
  const _RoomTitle({required this.board});

  final Board board;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          board.title,
          style: textTheme.titleMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        _CodeChip(board: board),
      ],
    );
  }
}

/// The board code; tapping it copies the code.
class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.board});

  final Board board;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final formatted = formatBoardCode(board.code);

    return Semantics(
      button: true,
      label: l10n.copyCode,
      value: formatted,
      excludeSemantics: true,
      child: Material(
        color: AppColors.mustard,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: board.code));
            if (context.mounted) _showMessage(context, l10n.codeCopied);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 3, 8, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                Text(
                  formatted,
                  textDirection: TextDirection.ltr,
                  style: textTheme.labelMedium?.copyWith(
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.copy_rounded, size: 14, color: AppColors.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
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

class _RoomBody extends StatelessWidget {
  const _RoomBody({required this.room, required this.session});

  final BoardRoom room;
  final BoardCanvasSession session;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _MembersStrip(room: room),
        Expanded(child: _CanvasArea(session: session)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: CanvasTools(controller: session.canvas),
        ),
      ],
    );
  }
}

/// Members of the room, under the top bar. The voice controls of a later
/// step go in this strip, next to each member.
class _MembersStrip extends StatelessWidget {
  const _MembersStrip({required this.room});

  final BoardRoom room;

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final member in room.members)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: MemberAvatar(member: member, size: 36),
              ),
            const Spacer(),
            PillLabel(
              text: l10n.boardSeats(room.members.length, room.board.maxPlayers),
              icon: Icons.group_outlined,
            ),
          ],
        ),
      ),
    );
  }
}

class _CanvasArea extends StatelessWidget {
  const _CanvasArea({required this.session});

  final BoardCanvasSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.loadState) {
        CanvasLoadState.loading => Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.canvasLoading,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
        CanvasLoadState.failed => PlaceholderView(
          icon: Icons.cloud_off_rounded,
          title: l10n.canvasLoadError,
          message: l10n.boardFailureMessage(
            session.loadFailure ?? BoardFailure.unknown,
          ),
          footer: FilledButton(
            onPressed: session.load,
            child: Text(l10n.retry),
          ),
        ),
        CanvasLoadState.ready => Stack(
          children: [
            Positioned.fill(
              child: DrawingCanvas(
                controller: session.canvas,
                semanticLabel: l10n.canvasLabel,
              ),
            ),
            if (session.showDraftBanner)
              PositionedDirectional(
                top: 8,
                start: 0,
                end: 0,
                child: Center(
                  child: DraftBanner(onDismiss: session.dismissDraftBanner),
                ),
              ),
          ],
        ),
      },
    );
  }
}
