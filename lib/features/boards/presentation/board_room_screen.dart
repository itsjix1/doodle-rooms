import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/coach_marks.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../canvas/application/board_canvas_session.dart';
import '../../canvas/application/canvas_providers.dart';
import '../../canvas/presentation/canvas_tools.dart';
import '../../canvas/presentation/drawing_canvas.dart';
import '../../canvas/presentation/room_canvas_widgets.dart';
import '../../challenge/application/challenge_providers.dart';
import '../../challenge/application/challenge_session.dart';
import '../../challenge/domain/challenge.dart';
import '../../challenge/presentation/challenge_room_view.dart';
import '../../challenge/presentation/picking_view.dart';
import '../../challenge/presentation/rounds_view.dart';
import '../../community/application/community_providers.dart';
import '../../community/domain/post.dart' show WorkRef;
import '../../community/presentation/widgets/publish_work_button.dart';
import '../../friends/presentation/invite_friends_sheet.dart';
import '../../ideas/presentation/idea_widgets.dart';
import '../../live/application/board_live_session.dart';
import '../../live/application/live_providers.dart';
import '../../live/application/live_diagnostics.dart';
import '../../live/presentation/live_diagnostics_sheet.dart';
import '../domain/room_people.dart';
import '../../live/presentation/live_widgets.dart';
import '../../progress/application/progress_providers.dart';
import '../../progress/presentation/member_profile_sheet.dart';
import '../../scrapbook/application/item_images.dart';
import '../../scrapbook/application/scrapbook_providers.dart';
import '../../scrapbook/application/scrapbook_session.dart';
import '../../scrapbook/data/image_processor.dart';
import '../../scrapbook/domain/board_item.dart';
import '../../scrapbook/presentation/add_photo.dart';
import '../../scrapbook/presentation/items_layer.dart';
import '../../scrapbook/presentation/note_editor_sheet.dart';
import '../../scrapbook/presentation/scrapbook_tools.dart';
import '../../scrapbook/rendering/scrapbook_export.dart';
import '../../voice/application/voice_controller.dart';
import '../../voice/application/voice_kick.dart';
import '../../voice/application/voice_providers.dart';
import '../../voice/domain/voice_failure.dart';
import '../../voice/presentation/voice_actions.dart';
import '../../voice/presentation/voice_panel.dart';
import '../../voice/presentation/voice_strip.dart';
import '../application/boards_providers.dart';
import '../data/room_tips_store.dart';
import '../domain/board.dart';
import '../domain/board_code.dart';
import '../domain/board_deletion.dart';
import '../domain/board_failure.dart';
import 'board_deletion_flow.dart';
import 'board_messages.dart';
import 'widgets/board_deletion_widgets.dart';
import 'widgets/confirm_dialog.dart';
import 'widgets/finish_vote_widgets.dart';
import 'widgets/member_avatar.dart';
import 'widgets/members_sheet.dart';

enum _RoomAction {
  share,
  invite,
  rounds,
  members,
  voteFinish,
  cancelVote,
  tips,
  leave,
  delete,
}

/// A board's room: the shared canvas with its tools, the members, and the
/// board code.
///
/// Strokes are saved with the Save button; until then they are kept as a
/// draft on the device. Leaving with unsaved strokes asks what to do with
/// them.
///
/// While the board is live, a [BoardLiveSession] shows the other members'
/// strokes and pens as they draw and who is in the room. Members vote to
/// finish the board from the menu; a finished board opens read-only.
///
/// A scrapbook has photos and notes above the drawing ([ScrapbookSession]).
/// They save themselves. A finished one can be shared as a picture.
///
/// A challenge is played in rounds instead, each with its own canvas
/// ([ChallengeSession]); its strokes save themselves too.
///
/// Members of a private live room can talk in voice ([VoiceController]);
/// leaving the room leaves voice too.
///
/// The live channel, presence and voice belong to the room, not to what it
/// shows: they stay through every phase of a challenge, and also when the
/// members finish the board, for those who are in the room then. They end
/// when the member leaves the room or is removed, or when the board expires.
/// A finished board that is opened later has none of them.
///
/// Someone who is no longer a member goes back home at once. Membership is
/// checked on the server when a [MemberRemovedMessage] names this user, when
/// the live channel reconnects or is refused, when voice drops them, and when
/// the app comes back from the background.
///
/// Any member can ask to delete the board for everyone, also a finished one.
/// While the others are asked, a banner shows who agreed. Votes are announced
/// like those to finish the board, and read again every [_deletionPoll] for
/// what nobody announces: a finished board opened later has no channel. Once
/// the board is deleted, whoever is inside goes home with a message.
///
/// The first time a user opens a live room, short tips point at the code,
/// the tools, the save button and the menu; the menu can show them again. A
/// challenge has tips of its own, shown while an idea is picked.
class BoardRoomScreen extends ConsumerStatefulWidget {
  const BoardRoomScreen({super.key, required this.boardId});

  final String boardId;

  @override
  ConsumerState<BoardRoomScreen> createState() => _BoardRoomScreenState();
}

class _BoardRoomScreenState extends ConsumerState<BoardRoomScreen> {
  /// Null only for a guest, whom the router never lets in.
  BoardCanvasSession? _session;

  /// While the board is live and the user is one of its members, and after
  /// it finished for as long as the room stays open.
  BoardLiveSession? _live;

  /// The photos and notes; null when the board is not a scrapbook.
  ScrapbookSession? _scrapbook;
  ItemImages? _images;

  /// The rounds; null when the board is not a challenge.
  ChallengeSession? _challenge;
  final _challengeTips = ChallengeTipTargets();

  /// Where the round was when it last changed.
  ChallengePhase? _phase;

  /// The last strokes of a round are being saved before leaving the room.
  bool _closing = false;

  /// How long leaving the room waits for them: they are kept as a draft too.
  static const _closeTimeout = Duration(seconds: 4);

  /// Who is here and the votes, whatever the type of the board.
  RoomLive? get _roomLive => _challenge ?? _live;

  /// Members in the room now; null when that is not known (a finished board
  /// that was opened later).
  Set<String>? get _online => switch (_roomLive) {
    final live? when live.status != LiveStatus.closed => live.onlineUserIds,
    _ => null,
  };

  /// A picked photo is being made ready for its upload.
  bool _preparingPhoto = false;

  /// The finished board is being rendered for sharing.
  bool _sharingImage = false;

  /// The members and who of them is in the room, for the voice panel.
  final _people = ValueNotifier<RoomPeople>(RoomPeople.empty);

  /// The members when the room was last read, by user id, with their
  /// names: those missing next time left the board.
  Map<String, String>? _knownMembers;

  late final LiveDiagnosticsRegistry _diagnostics;

  /// The room is closing: sessions still notify as they close.
  bool _disposing = false;

  /// While the board is private and live and the user is a member, and
  /// after it finished for as long as the room stays open.
  VoiceController? _voice;
  VoiceStatus? _voiceStatus;
  late final AppLifecycleListener _lifecycle;
  ProviderSubscription<AsyncValue<BoardRoom>>? _roomSubscription;

  /// Whether the board was live when the room first loaded: a board that
  /// finishes while the room is open gets a celebration.
  bool? _wasLive;
  bool _celebrated = false;
  bool _voting = false;

  /// This user is leaving the board themselves.
  bool _leaving = false;

  /// This user turned out not to be a member any more.
  bool _removed = false;

  /// The server still has to say whether this user is a member.
  bool _membershipDoubt = false;
  Timer? _membershipRetry;
  bool _wasInBackground = false;

  static const _membershipRetryDelay = Duration(seconds: 5);

  /// Asks whether there is a request to delete the board.
  Timer? _deletionTimer;
  ProviderSubscription<AsyncValue<BoardDeletionRequest?>>?
  _deletionSubscription;
  static const _deletionPoll = Duration(seconds: 30);

  /// This user is asking for the deletion, or answering.
  bool _answeringDeletion = false;

  /// The first-time tips are on screen.
  bool _showingTips = false;

  /// Whether the tips were already considered for this visit.
  bool _tipsChecked = false;

  // What the tips point at.
  final _codeKey = GlobalKey(debugLabel: 'roomCode');
  final _toolsKey = GlobalKey(debugLabel: 'roomTools');
  final _saveKey = GlobalKey(debugLabel: 'roomSave');
  final _menuKey = GlobalKey(debugLabel: 'roomMenu');

  @override
  void initState() {
    super.initState();
    _diagnostics = ref.read(liveDiagnosticsProvider);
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
        if (state != AppLifecycleState.resumed) {
          _session?.flushDraft();
          _challenge?.canvas?.flushDraft();
        }
        _voice?.appLifecycleChanged(state);
        switch (state) {
          case AppLifecycleState.hidden || AppLifecycleState.paused:
            if (!_wasInBackground) {
              _challenge?.appPaused();
              // Out of the room for the others until the app is back.
              _roomLive?.setAway(true);
            }
            _wasInBackground = true;
          case AppLifecycleState.resumed when _wasInBackground:
            _wasInBackground = false;
            _roomLive?.setAway(false);
            _challenge?.appResumed();
            _checkMembership();
          case _:
            break;
        }
      },
    );
    _roomSubscription = ref.listenManual(boardRoomProvider(widget.boardId), (
      _,
      next,
    ) {
      _onRoomState(next);
    }, fireImmediately: true);
    _deletionSubscription = ref.listenManual(
      boardDeletionProvider(widget.boardId),
      _onDeletionState,
    );
    _deletionTimer = Timer.periodic(_deletionPoll, (_) => _pollDeletion());
  }

  @override
  void dispose() {
    _disposing = true;
    _lifecycle.dispose();
    _membershipRetry?.cancel();
    _roomSubscription?.close();
    _deletionTimer?.cancel();
    _deletionSubscription?.close();
    _closeVoice();
    // Before the live channel: it lets go of an item still held.
    _scrapbook?.dispose();
    _images?.dispose();
    _closeChallenge();
    _live?.dispose();
    _session?.dispose();
    _people.dispose();
    _diagnostics.release(widget.boardId);
    super.dispose();
  }

  void _onRoomState(AsyncValue<BoardRoom> state) {
    if (!state.isLoading) {
      if (state.hasError) {
        _onRoomError(state.error!);
        return;
      }
      _membershipDoubt = false;
      _membershipRetry?.cancel();
    }
    if (state.value case final room?) _onRoom(room);
  }

  /// The room could not be read again. One that never opened says so in the
  /// page instead.
  void _onRoomError(Object error) {
    final failure = boardFailureOf(error);
    if (_wasLive == null) {
      if (failure == BoardFailure.boardDeleted) {
        // Its draft may still be loading.
        _session?.finish();
        _forgetBoard();
      }
      return;
    }
    switch (failure) {
      case BoardFailure.boardDeleted:
        _onRemoved(deleted: true);
      case BoardFailure.boardNotFound || BoardFailure.notAMember:
        _onRemoved();
      case _ when _membershipDoubt:
        _membershipRetry?.cancel();
        _membershipRetry = Timer(_membershipRetryDelay, _checkMembership);
      case _:
        break;
    }
  }

  /// Asks the server whether this user is still a member, by reading the
  /// room again. Tries until there is an answer.
  void _checkMembership() {
    if (!mounted || _removed || _leaving || _wasLive == null) return;
    _membershipDoubt = true;
    ref.invalidate(boardRoomProvider(widget.boardId));
  }

  /// Keeps nothing of a board that was deleted, and takes it and its posts
  /// off the lists.
  void _forgetBoard() {
    // Not a draft either: there is nothing to come back to.
    _session?.discardUnsaved().ignore();
    _challenge?.canvas?.discardUnsaved().ignore();
    ref.read(mediaCacheProvider).removeBoard(widget.boardId).ignore();
    // Not while the room is still being read.
    scheduleMicrotask(() {
      if (!mounted) return;
      ref
        ..invalidate(myBoardsProvider)
        ..invalidate(finishedBoardsProvider)
        ..invalidate(postListProvider)
        ..invalidate(noticesProvider);
    });
  }

  /// This user was removed (or left on another device), or the board was
  /// [deleted]: stops the live channel and voice, and goes home with a
  /// message.
  void _onRemoved({bool deleted = false}) {
    if (!mounted || _removed || _leaving) return;
    _removed = true;
    _membershipRetry?.cancel();
    _deletionTimer?.cancel();
    if (deleted) _forgetBoard();
    _closeLive();
    _closeChallenge();
    _closeVoice();
    _forgetPhotos();
    ref.invalidate(myBoardsProvider);
    final title = ref
        .read(boardRoomProvider(widget.boardId))
        .value
        ?.board
        .title;
    _rebuild();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Unsaved strokes stay as a draft: the code still lets them back in.
      if (!deleted) _session?.flushDraft();
      final l10n = AppLocalizations.of(context);
      _showMessage(context, switch (title) {
        null when deleted => l10n.roomDeletedTitle,
        null => l10n.boardErrorNotAMember,
        final title when deleted => l10n.boardDeletedNamed(title),
        final title => l10n.removedFromBoard(title),
      });
      context.go(AppRoutes.home);
    });
  }

  /// The board or its members were (re)read.
  void _onRoom(BoardRoom room) {
    final session = _session;
    final userId = ref.read(authUserIdProvider);
    if (session == null || userId == null) return;
    final live = room.board.isLive();
    _wasLive ??= live;
    // Finished by its members while they are in the room: they are still
    // together, so only the drawing ends.
    final stayLive = _wasLive! && room.board.isFinished;
    _noticeMembersLeft(room, userId, live: live || stayLive);
    if (room.board.type == BoardType.scrapbook) {
      _openScrapbook(userId, readOnly: !live);
      _scrapbook!.updateMembers(room.members);
    }
    if (room.board.type == BoardType.challenge) {
      _openChallenge(userId, room.members, readOnly: !live);
      _challenge!.updateMembers(room.members);
    }

    if (!live) {
      session.finish();
      _scrapbook?.finish();
      _challenge?.finish(stayLive: stayLive);
      if (stayLive) {
        // Nobody holds an item any more.
        _scrapbook?.attachLive(null);
        _live
          ?..finish()
          ..updateMembers(room.members);
      } else {
        _closeLive();
        _closeVoice();
      }
      if (stayLive && !_celebrated) {
        _celebrated = true;
        ref
          ..invalidate(myBoardsProvider)
          ..invalidate(finishedBoardsProvider)
          ..invalidate(progressProvider);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showBoardFinishedDialog(context);
        });
      }
      _syncPeople();
      _rebuild();
      return;
    }

    final me = room.members.where((m) => m.userId == userId).firstOrNull;
    if (me == null) return;
    // Those of a challenge wait for an idea to be picked.
    if (_challenge == null) _maybeShowTips(userId);
    if (room.board.visibility == BoardVisibility.private) {
      _openVoice();
    } else {
      _closeVoice();
    }
    if (_challenge != null) {
      _syncPeople();
      _rebuild();
      return;
    }
    final existing = _live;
    if (existing != null) {
      existing.updateMembers(room.members);
      _syncPeople();
      return;
    }
    final liveSession = _live = BoardLiveSession(
      boardId: widget.boardId,
      me: me,
      members: room.members,
      canvasSession: session,
      strokes: ref.read(strokesRepositoryProvider),
      channels: ref.read(boardChannelFactoryProvider),
      onVotesChanged: _refreshVotes,
      onMembersStale: () => ref.invalidate(boardRoomProvider(widget.boardId)),
      onMembershipDoubt: _checkMembership,
      items: _scrapbook,
    )..addListener(_syncPeople);
    _scrapbook?.attachLive(liveSession);
    _syncPeople();
    _rebuild();
  }

  /// Says who left the board since the room was last read.
  void _noticeMembersLeft(BoardRoom room, String userId, {required bool live}) {
    final known = _knownMembers;
    final now = _knownMembers = {
      for (final m in room.members) m.userId: m.displayName,
    };
    if (known != null && !setEquals({...known.keys}, {...now.keys})) {
      // Whoever joins cancels a request to delete the board, and whoever
      // leaves takes their answer with them.
      _refreshDeletion();
    }
    if (known == null || !live || _leaving || _removed) return;
    if (!now.containsKey(userId)) return;
    final left = [
      for (final MapEntry(:key, :value) in known.entries)
        if (key != userId && !now.containsKey(key)) value,
    ];
    if (left.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context);
      for (final name in left) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(l10n.memberLeftBoard(name.trim())),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    });
  }

  /// The members and who is in the room, for those that follow it.
  void _syncPeople() {
    if (!mounted || _disposing) return;
    final room = ref.read(boardRoomProvider(widget.boardId)).value;
    final people = RoomPeople(
      members: room?.members ?? const [],
      online: _online,
    );
    if (people == _people.value) return;
    // Not while widgets build: the voice panel rebuilds from it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _people.value = people;
      });
    } else {
      _people.value = people;
    }
  }

  void _openScrapbook(String userId, {required bool readOnly}) {
    if (_scrapbook != null) return;
    final media = ref.read(mediaRepositoryProvider);
    final cache = ref.read(mediaCacheProvider);
    final scrapbook = _scrapbook = ScrapbookSession(
      boardId: widget.boardId,
      userId: userId,
      repository: ref.read(boardItemsRepositoryProvider),
      media: media,
      cache: cache,
      readOnly: readOnly,
      onFailure: _onSaveFailure,
    );
    _images = ItemImages(
      media: media,
      cache: cache,
      localBytes: scrapbook.pendingBytes,
    );
    scrapbook.load();
  }

  void _openChallenge(
    String userId,
    List<BoardMember> members, {
    required bool readOnly,
  }) {
    if (_challenge != null) return;
    _challenge = ChallengeSession(
      boardId: widget.boardId,
      userId: userId,
      members: members,
      repository: ref.read(challengeRepositoryProvider),
      drafts: ref.read(draftStoreProvider),
      channels: ref.read(boardChannelFactoryProvider),
      readOnly: readOnly,
      onVotesChanged: _refreshVotes,
      onMembersStale: _reloadRoom,
      onMembershipDoubt: _checkMembership,
      onBoardClosed: _reloadRoom,
      onFailure: _onSaveFailure,
    )..addListener(_onChallengeChanged);
  }

  void _closeChallenge() {
    _challenge
      ?..removeListener(_onChallengeChanged)
      ..dispose();
    _challenge = null;
  }

  void _reloadRoom() {
    if (mounted) ref.invalidate(boardRoomProvider(widget.boardId));
  }

  /// The tips of a challenge point at things that are only there while an
  /// idea is picked.
  void _onChallengeChanged() {
    _syncPeople();
    final userId = ref.read(authUserIdProvider);
    final challenge = _challenge;
    if (!mounted || userId == null || challenge == null) return;
    if (challenge.readOnly) return;
    final phase = challenge.round?.phase;
    if (phase != _phase) {
      final before = _phase;
      _phase = phase;
      if (before != null && phase == ChallengePhase.reveal) {
        // The round counts now that its drawings are saved.
        ref.invalidate(progressProvider);
      }
    }
    if (phase == ChallengePhase.picking) {
      _maybeShowTips(userId);
    } else if (_showingTips && _tipsOverPicking) {
      // The round started: there is drawing to do.
      _showingTips = false;
      _tipsChecked = false;
      _rebuild();
    }
  }

  /// Something that saves itself (a photo, a note, the strokes of a round)
  /// could not be saved.
  void _onSaveFailure(BoardFailure failure) {
    if (!mounted) return;
    _showMessage(
      context,
      AppLocalizations.of(context).boardFailureMessage(failure),
    );
    switch (failure) {
      case BoardFailure.notAMember:
        _checkMembership();
      case BoardFailure.boardClosed:
        ref.invalidate(boardRoomProvider(widget.boardId));
      case _:
        break;
    }
  }

  /// Someone who is no longer on the board keeps no copies of its photos.
  void _forgetPhotos() {
    if (_scrapbook == null) return;
    ref.read(mediaCacheProvider).removeBoard(widget.boardId).ignore();
  }

  Offset? get _visibleCenter {
    final viewport = _session?.canvas.viewport;
    if (viewport == null || viewport.size.isEmpty) return null;
    final visible = viewport.visibleLogicalRect;
    return visible.isEmpty ? null : visible.center;
  }

  /// Says why nothing can be added now; true when something can.
  bool _canAdd({required bool image}) {
    final failure = _scrapbook?.addFailure(image: image);
    if (failure == null) return true;
    _showMessage(
      context,
      AppLocalizations.of(context).boardFailureMessage(failure),
    );
    return false;
  }

  Future<void> _addPhoto({required bool camera}) async {
    if (_preparingPhoto || !_canAdd(image: true)) return;
    final bytes = await pickPhoto(
      context,
      source: ref.read(photoSourceProvider),
      permission: ref.read(cameraPermissionProvider),
      camera: camera,
    );
    if (bytes == null || !mounted) return;
    setState(() => _preparingPhoto = true);
    try {
      final photo = await ref.read(imageProcessorProvider)(bytes);
      // The board may have filled up or finished in the meantime.
      if (!mounted || !_canAdd(image: true)) return;
      _scrapbook?.addImage(photo, center: _visibleCenter);
    } on Object catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      _showMessage(
        context,
        error is UnreadableImageException
            ? l10n.photoUnreadable
            : l10n.photoSourceFailed,
      );
    } finally {
      if (mounted) setState(() => _preparingPhoto = false);
    }
  }

  Future<void> _addNote() async {
    if (!_canAdd(image: false)) return;
    final note = await showNoteEditorSheet(context);
    if (note == null || !mounted || !_canAdd(image: false)) return;
    _scrapbook?.addNote(note, center: _visibleCenter);
  }

  Future<void> _editNote(BoardItem item) async {
    final content = item.content;
    if (content is! NoteContent) return;
    final note = await showNoteEditorSheet(context, initial: content);
    if (note != null) _scrapbook?.editNote(item.id, note);
  }

  Future<void> _deleteItem(BoardItem item) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.itemDeleteTitle,
      message: l10n.itemDeleteMessage,
      confirmLabel: l10n.itemDeleteConfirm,
      destructive: true,
    );
    if (confirmed) await _scrapbook?.delete(item.id);
  }

  /// Renders the finished scrapbook into a picture and opens the share
  /// sheet.
  Future<void> _shareAsImage(Board board) async {
    final scrapbook = _scrapbook;
    final images = _images;
    final session = _session;
    if (scrapbook == null || images == null || session == null) return;
    final l10n = AppLocalizations.of(context);
    final share = ref.read(shareImageProvider);
    setState(() => _sharingImage = true);
    try {
      final png = await renderScrapbookPng(
        strokes: session.canvas.document.committed,
        items: scrapbook.items,
        loadImage: (path, maxSide) async {
          try {
            final bytes = await images.loadBytes(path);
            return await decodeImage(bytes, maxSide: maxSide);
          } on BoardFailureException catch (error) {
            // Deleted with the account of whoever added it.
            if (error.failure == BoardFailure.itemGone) return null;
            rethrow;
          }
        },
      );
      await share(png, subject: board.title);
    } on BoardFailureException {
      if (mounted) _showMessage(context, l10n.shareAsImageMissing);
    } on Object {
      if (mounted) _showMessage(context, l10n.shareAsImageFailed);
    } finally {
      if (mounted) setState(() => _sharingImage = false);
    }
  }

  RoomTips get _tips => _challenge == null ? RoomTips.room : RoomTips.challenge;

  /// The tips on screen were opened while an idea was picked.
  bool _tipsOverPicking = false;

  void _showTips() => setState(() {
    _showingTips = true;
    _tipsOverPicking = _challenge?.round?.phase == ChallengePhase.picking;
  });

  /// Shows the tips once per user, the first time they open a live room.
  Future<void> _maybeShowTips(String userId) async {
    if (_tipsChecked) return;
    _tipsChecked = true;
    final bool seen;
    try {
      seen = await ref.read(roomTipsStoreProvider).hasSeen(userId, _tips);
    } catch (_) {
      // Preferences unavailable: better no tips than tips every time.
      return;
    }
    if (seen || !mounted) return;
    // After the room has drawn the elements the tips point at.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _session?.readOnly != false) return;
      if (ref.read(boardRoomProvider(widget.boardId)).value?.board.isLive() ??
          false) {
        if (_challenge case final challenge?
            when challenge.round?.phase != ChallengePhase.picking) {
          // Too late for this round.
          _tipsChecked = false;
          return;
        }
        _showTips();
      }
    });
  }

  void _finishTips() {
    setState(() => _showingTips = false);
    final userId = ref.read(authUserIdProvider);
    if (userId == null) return;
    ref.read(roomTipsStoreProvider).markSeen(userId, _tips).ignore();
  }

  void _openVoice() {
    if (_voice != null) return;
    _voice = VoiceController(
      boardId: widget.boardId,
      tokens: ref.read(voiceTokenRepositoryProvider),
      createRoom: ref.read(voiceRoomFactoryProvider),
      micPermission: ref.read(micPermissionProvider),
    )..addListener(_onVoiceChanged);
    _voiceStatus = VoiceStatus.idle;
    _rebuild();
  }

  void _closeVoice() {
    final voice = _voice;
    if (voice == null) return;
    _voice = null;
    voice
      ..removeListener(_onVoiceChanged)
      ..dispose();
    _rebuild();
  }

  /// Says why voice failed; a refusal about the board reloads it.
  void _onVoiceChanged() {
    final voice = _voice;
    if (voice == null || !mounted) return;
    final previous = _voiceStatus;
    _voiceStatus = voice.status;
    final failure = voice.failure;
    if (voice.status != VoiceStatus.failed ||
        previous == VoiceStatus.failed ||
        failure == null) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.voiceFailureMessage(failure))),
      );
    switch (failure) {
      case VoiceFailure.notAMember:
        _checkMembership();
      case VoiceFailure.boardClosed || VoiceFailure.voiceNotAvailable:
        ref.invalidate(boardRoomProvider(widget.boardId));
        final board = ref.read(boardRoomProvider(widget.boardId)).value?.board;
        if (board?.isFinished ?? false) {
          // The server gives no more voice for this finished board. Not
          // while the controller is still telling its listeners.
          scheduleMicrotask(() {
            if (mounted && identical(voice, _voice)) _closeVoice();
          });
        }
      case _:
        break;
    }
  }

  void _openVoicePanel() {
    final voice = _voice;
    if (voice == null) return;
    _syncPeople();
    showVoicePanel(context, voice: voice, people: _people);
  }

  void _openDiagnostics() {
    final room = ref.read(boardRoomProvider(widget.boardId)).value;
    showLiveDiagnosticsSheet(
      context,
      diagnostics: _diagnostics.of(widget.boardId),
      live: _roomLive,
      voice: _voice,
      memberIds: [for (final m in room?.members ?? const []) m.userId],
      userId: ref.read(authUserIdProvider),
    );
  }

  void _closeLive() {
    final live = _live;
    if (live == null) return;
    _live = null;
    _scrapbook?.attachLive(null);
    live.dispose();
  }

  /// Votes (and maybe the board status) changed: read them again.
  void _refreshVotes() {
    if (!mounted) return;
    ref
      ..invalidate(finishVotesProvider(widget.boardId))
      ..invalidate(boardRoomProvider(widget.boardId));
    _refreshDeletion();
  }

  void _refreshDeletion() {
    // Rooms are also read while widgets build.
    scheduleMicrotask(() {
      if (mounted && !_removed) {
        ref.invalidate(boardDeletionProvider(widget.boardId));
      }
    });
  }

  void _pollDeletion() {
    if (!mounted || _removed || _leaving || _wasLive == null) return;
    if (_wasInBackground) return;
    ref.invalidate(boardDeletionProvider(widget.boardId));
    final pending = ref.read(boardDeletionProvider(widget.boardId)).value;
    // Nobody tells this room when members leave.
    if (pending != null && _online == null) _reloadRoom();
  }

  void _onDeletionState(
    AsyncValue<BoardDeletionRequest?>? previous,
    AsyncValue<BoardDeletionRequest?> next,
  ) {
    if (next.isLoading) return;
    if (next.hasError) {
      // Deleted, or no longer on it.
      if (boardFailureOf(next.error!) == BoardFailure.notAMember) {
        _checkMembership();
      }
      return;
    }
    final before = previous?.value;
    final now = next.value;
    final userId = ref.read(authUserIdProvider);
    if (before?.id == now?.id &&
        before?.votes.contains(userId) == now?.votes.contains(userId)) {
      return;
    }
    // Their badges.
    ref
      ..invalidate(myBoardsProvider)
      ..invalidate(finishedBoardsProvider);
  }

  /// Asks all members to delete the board, or deletes it when this user is
  /// alone on it.
  Future<void> _deleteForEveryone() async {
    final room = ref.read(boardRoomProvider(widget.boardId)).value;
    if (room == null || _answeringDeletion) return;
    await _changeDeletion(
      () => askToDeleteBoard(
        context,
        ref.read(boardsRepositoryProvider),
        boardId: widget.boardId,
        alone: room.members.length == 1,
      ),
      message: (l10n) => l10n.deletionAsked,
    );
  }

  Future<void> _answerDeletion(
    BoardDeletionRequest request, {
    required bool agree,
  }) async {
    if (_answeringDeletion) return;
    final repository = ref.read(boardsRepositoryProvider);
    if (agree) {
      final l10n = AppLocalizations.of(context);
      final members =
          ref.read(boardRoomProvider(widget.boardId)).value?.members ??
          const <BoardMember>[];
      final userId = ref.read(authUserIdProvider);
      final last = userId != null && request.waitsOnlyFor(userId, members);
      final confirmed = await showConfirmDialog(
        context,
        title: l10n.deletionYesConfirmTitle,
        message: last
            ? l10n.deletionYesConfirmLast
            : l10n.deletionYesConfirmMessage,
        confirmLabel: l10n.deletionYes,
        destructive: true,
        cancelByDefault: true,
      );
      if (!confirmed || !mounted) return;
    }
    await _changeDeletion(
      () => repository.voteDeletion(request.id, agree: agree),
      message: (l10n) =>
          agree ? l10n.deletionVoteRecorded : l10n.deletionCancelled,
    );
  }

  /// Runs [change] and tells the others. It gives null when the user changed
  /// their mind.
  Future<void> _changeDeletion(
    Future<BoardDeletionState?> Function() change, {
    required String Function(AppLocalizations l10n) message,
  }) async {
    setState(() => _answeringDeletion = true);
    try {
      final result = await change();
      if (result == null) return;
      // Before the channel closes. The others read what changed, or that the
      // board is gone.
      _roomLive?.sendVoteChanged();
      if (!mounted) return;
      if (result.deleted) {
        _onRemoved(deleted: true);
        return;
      }
      _refreshDeletion();
      _showMessage(context, message(AppLocalizations.of(context)));
    } catch (error) {
      if (!mounted) return;
      final failure = boardFailureOf(error);
      if (failure == BoardFailure.notAMember) {
        // Someone else's answer came first, or this user was removed.
        _checkMembership();
        return;
      }
      _showMessage(
        context,
        AppLocalizations.of(context).boardFailureMessage(
          failure,
          retryAfter: error is BoardFailureException ? error.retryAfter : null,
        ),
      );
      _refreshDeletion();
    } finally {
      if (mounted) setState(() => _answeringDeletion = false);
    }
  }

  void _rebuild() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  /// Back to wherever the room was opened from; home when it was opened
  /// directly (after creating a board, or from a link).
  void _close() {
    // Photos and rounds may have unlocked something.
    ref.invalidate(progressProvider);
    context.canPop() ? context.pop() : context.go(AppRoutes.home);
  }

  Future<void> _requestClose() async {
    if (_challenge case final challenge? when challenge.hasUnsaved) {
      if (_closing) return;
      _closing = true;
      await challenge.saveNow().timeout(
        _closeTimeout,
        onTimeout: () => BoardFailure.network,
      );
      _closing = false;
      if (!mounted) return;
    }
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
    if (_scrapbook?.isAdding ?? false) {
      final l10n = AppLocalizations.of(context);
      final leave = await showConfirmDialog(
        context,
        title: l10n.leaveAddingTitle,
        message: l10n.leaveAddingMessage,
        confirmLabel: l10n.leaveAddingConfirm,
        destructive: true,
      );
      if (!leave || !mounted) return;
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
    final userId = ref.read(authUserIdProvider);
    final deletes =
        userId != null &&
        (ref
                .read(boardDeletionProvider(widget.boardId))
                .value
                ?.waitsOnlyFor(
                  userId,
                  ref.read(boardRoomProvider(widget.boardId)).value?.members ??
                      const [],
                ) ??
            false);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.leaveBoardConfirmTitle,
      message: deletes
          ? l10n.leaveBoardDeletesMessage
          : l10n.leaveBoardConfirmMessage,
      confirmLabel: l10n.leaveBoardConfirm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _leaving = true;
    try {
      await ref.read(boardsRepositoryProvider).leaveBoard(widget.boardId);
      // Also for this user's other devices. Leaving took their finish vote
      // away.
      if (_roomLive case final live?) {
        live
          ..sendMemberRemoved(live.userId)
          ..sendVoteChanged();
      }
      // A draft for a board you left is of no use.
      await _session?.discardUnsaved();
      await _challenge?.canvas?.discardUnsaved();
      _forgetPhotos();
      ref.invalidate(myBoardsProvider);
      // Its posts are gone too.
      if (deletes) _forgetBoard();
      if (mounted) context.go(AppRoutes.home);
    } catch (error) {
      _leaving = false;
      if (!mounted) return;
      final failure = boardFailureOf(error);
      if (failure == BoardFailure.notAMember) {
        // Removed a moment ago, or the board was deleted.
        _checkMembership();
        return;
      }
      _showMessage(context, l10n.boardFailureMessage(failure));
    }
  }

  Future<void> _voteFinish() async {
    final session = _session;
    if (session == null || _voting) return;
    final l10n = AppLocalizations.of(context);
    if (_scrapbook?.isAdding ?? false) {
      // The vote may finish the board, and the new items would be lost.
      _showMessage(context, l10n.leaveAddingTitle);
      return;
    }
    // The vote may finish the board, and the round with it.
    if (_challenge?.hasUnsaved ?? false) {
      final failure = await _challenge?.saveNow();
      if (!mounted) return;
      if (failure != null) {
        _showMessage(context, l10n.boardFailureMessage(failure));
        return;
      }
    }
    if (session.hasUnsaved) {
      if (!await showSaveBeforeVoteDialog(context) || !mounted) return;
      if (!await _save() || !mounted) return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.finishConfirmTitle,
      message: l10n.finishConfirmMessage,
      confirmLabel: l10n.finishConfirm,
    );
    if (!confirmed || !mounted) return;
    await _changeVote(vote: true);
  }

  Future<void> _changeVote({required bool vote}) async {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(boardsRepositoryProvider);
    setState(() => _voting = true);
    try {
      final result = vote
          ? await repository.voteFinish(widget.boardId)
          : await repository.cancelFinishVote(widget.boardId);
      _roomLive?.sendVoteChanged();
      if (!mounted) return;
      ref.invalidate(finishVotesProvider(widget.boardId));
      if (result.finished) {
        ref.invalidate(boardRoomProvider(widget.boardId));
      } else {
        _showMessage(
          context,
          vote ? l10n.finishVoteRecorded : l10n.finishVoteWithdrawn,
        );
      }
    } catch (error) {
      if (!mounted) return;
      final failure = boardFailureOf(error);
      _showMessage(context, l10n.boardFailureMessage(failure));
      if (failure == BoardFailure.boardClosed) _refreshVotes();
    } finally {
      if (mounted) setState(() => _voting = false);
    }
  }

  Future<void> _openMembers() async {
    final boardId = widget.boardId;
    final tokens = ref.read(voiceTokenRepositoryProvider);
    final board = ref.read(boardRoomProvider(boardId)).value?.board;
    final hasVoice = board?.visibility == BoardVisibility.private;
    await showMembersSheet(
      context,
      boardId,
      // May run after the sheet, or even this room, was closed.
      onRemoved: (userId) {
        if (hasVoice) {
          kickFromVoice(tokens, boardId: boardId, userId: userId).ignore();
        }
        _roomLive?.sendMemberRemoved(userId);
        if (!mounted) return;
        ref
          ..invalidate(boardRoomProvider(boardId))
          ..invalidate(myBoardsProvider);
      },
    );
    // A removed member's finish vote went with them, and roles may have
    // changed.
    _roomLive?.sendVoteChanged();
    if (mounted) ref.invalidate(finishVotesProvider(widget.boardId));
    _refreshDeletion();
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
    final live = _live;
    final readOnly =
        (session?.readOnly ?? false) || (data != null && !data.board.isLive());
    final votes = data != null && !readOnly
        ? ref.watch(finishVotesProvider(widget.boardId)).value
        : null;
    final voted = votes?.contains(userId) ?? false;
    final deletion = ref.watch(boardDeletionProvider(widget.boardId)).value;
    final scrapbook = _scrapbook;
    final challenge = _challenge;

    return ListenableBuilder(
      listenable: Listenable.merge([session, live, scrapbook, challenge]),
      builder: (context, _) {
        final hasUnsaved =
            (session?.hasUnsaved ?? false) ||
            (scrapbook?.isAdding ?? false) ||
            // Leaving while a round is drawn saves what is new first.
            challenge?.canvas != null;
        final picking = challenge?.round?.phase == ChallengePhase.picking;
        final showTips = _showingTips && data != null && !readOnly;
        return PopScope(
          // Unsaved strokes: ask first. Opened without a page below (go):
          // system back goes home instead of leaving the app. While the
          // tips are open, back closes them.
          canPop: !showTips && !hasUnsaved && context.canPop(),
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (showTips) {
              _finishTips();
            } else if (hasUnsaved) {
              _requestClose();
            } else {
              context.go(AppRoutes.home);
            }
          },
          child: Stack(
            children: [
              Scaffold(
                appBar: AppBar(
                  toolbarHeight: 64,
                  leading: BackButton(onPressed: _requestClose),
                  // Next to the back button, so a long title gives way to the
                  // save button instead of running under it.
                  centerTitle: false,
                  titleSpacing: 0,
                  title: data == null
                      ? null
                      : _RoomTitle(
                          board: data.board,
                          codeKey: _codeKey,
                          onDiagnostics: _openDiagnostics,
                        ),
                  actions: [
                    if (data != null &&
                        session != null &&
                        !readOnly &&
                        data.board.type != BoardType.challenge)
                      SaveDrawingButton(
                        key: _saveKey,
                        unsavedCount: session.unsavedCount,
                        saving: session.isSaving,
                        onPressed: _save,
                      ),
                    if (data != null && readOnly && scrapbook != null)
                      _ShareAsImageButton(
                        busy: _sharingImage,
                        onPressed:
                            session?.loadState == CanvasLoadState.ready &&
                                scrapbook.loadState == ItemsLoadState.ready
                            ? () => _shareAsImage(data.board)
                            : null,
                      ),
                    if (data != null)
                      PopupMenuButton<_RoomAction>(
                        key: _menuKey,
                        tooltip: l10n.roomMenuLabel,
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (action) => switch (action) {
                          _RoomAction.share => _share(data.board),
                          _RoomAction.invite => showInviteFriends(
                            context,
                            widget.boardId,
                          ),
                          _RoomAction.rounds => showRounds(context, challenge!),
                          _RoomAction.members => _openMembers(),
                          _RoomAction.voteFinish => _voteFinish(),
                          _RoomAction.cancelVote => _changeVote(vote: false),
                          _RoomAction.tips => _showTips(),
                          _RoomAction.leave => _leave(),
                          _RoomAction.delete => _deleteForEveryone(),
                        },
                        itemBuilder: (context) => [
                          if (!readOnly) ...[
                            PopupMenuItem(
                              value: _RoomAction.share,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.ios_share_rounded),
                                title: Text(l10n.shareBoard),
                              ),
                            ),
                            if (data.board.visibility ==
                                BoardVisibility.private)
                              PopupMenuItem(
                                value: _RoomAction.invite,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.person_add_alt_rounded,
                                  ),
                                  title: Text(l10n.inviteFriends),
                                ),
                              ),
                            if (challenge != null)
                              PopupMenuItem(
                                value: _RoomAction.rounds,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.history_rounded),
                                  title: Text(l10n.challengeRounds),
                                ),
                              ),
                            if (isAdmin)
                              PopupMenuItem(
                                value: _RoomAction.members,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.manage_accounts_outlined,
                                  ),
                                  title: Text(l10n.manageMembers),
                                ),
                              ),
                            if (votes != null)
                              PopupMenuItem(
                                value: voted
                                    ? _RoomAction.cancelVote
                                    : _RoomAction.voteFinish,
                                enabled: !_voting,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    voted
                                        ? Icons.outlined_flag_rounded
                                        : Icons.flag_rounded,
                                  ),
                                  title: Text(
                                    voted
                                        ? l10n.finishCancelVote
                                        : l10n.finishVote,
                                  ),
                                ),
                              ),
                            PopupMenuItem(
                              value: _RoomAction.tips,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.lightbulb_outline_rounded,
                                ),
                                title: Text(l10n.tipsShow),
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
                                  style: const TextStyle(
                                    color: AppColors.error,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          PopupMenuItem(
                            value: _RoomAction.delete,
                            // One request at a time: the banner has it.
                            enabled: deletion == null && !_answeringDeletion,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              enabled: deletion == null && !_answeringDeletion,
                              leading: const Icon(Icons.delete_outline_rounded),
                              iconColor: AppColors.error,
                              textColor: AppColors.error,
                              title: Text(l10n.deleteBoard),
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
                    AsyncValue(value: final BoardRoom room)
                        when session != null =>
                      _RoomBody(
                        room: room,
                        session: session,
                        live: live,
                        online: _online,
                        challenge: challenge,
                        challengeTips: _challengeTips,
                        voice: _voice,
                        onOpenVoicePanel: _openVoicePanel,
                        votes: votes,
                        readOnly: readOnly,
                        toolsKey: _toolsKey,
                        scrapbook: scrapbook,
                        images: _images,
                        scrapbookActions: ScrapbookActions(
                          addFromGallery: () => _addPhoto(camera: false),
                          takePhoto: () => _addPhoto(camera: true),
                          addNote: _addNote,
                          editNote: _editNote,
                          delete: _deleteItem,
                        ),
                        preparingPhoto: _preparingPhoto,
                        deletionBanner: deletion == null || userId == null
                            ? null
                            : BoardDeletionBanner(
                                request: deletion,
                                members: room.members,
                                userId: userId,
                                busy: _answeringDeletion,
                                onVote: (agree) =>
                                    _answerDeletion(deletion, agree: agree),
                              ),
                      ),
                    AsyncValue(error: final Object error) => _RoomError(
                      failure: boardFailureOf(error),
                      onRetry: () =>
                          ref.invalidate(boardRoomProvider(widget.boardId)),
                    ),
                    _ => const Center(child: CircularProgressIndicator()),
                  },
                ),
              ),
              if (showTips)
                Positioned.fill(
                  child: CoachMarks(
                    steps: [
                      CoachMarkStep(
                        target: _codeKey,
                        message: l10n.tipRoomCode,
                      ),
                      if (challenge == null) ...[
                        CoachMarkStep(
                          target: _toolsKey,
                          message: l10n.tipToolbar,
                        ),
                        CoachMarkStep(target: _saveKey, message: l10n.tipSave),
                        CoachMarkStep(target: _menuKey, message: l10n.tipMenu),
                      ] else ...[
                        if (picking) ...[
                          CoachMarkStep(
                            target: _challengeTips.idea,
                            message: l10n.tipChallengeIdea,
                          ),
                          CoachMarkStep(
                            target: _challengeTips.change,
                            message: l10n.tipChallengeChange,
                          ),
                          CoachMarkStep(
                            target: _challengeTips.ready,
                            message: l10n.tipChallengeReady,
                          ),
                        ],
                        CoachMarkStep(
                          target: _menuKey,
                          message: l10n.tipChallengeMenu,
                        ),
                      ],
                    ],
                    onFinished: _finishTips,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Shares a finished scrapbook as a picture.
class _ShareAsImageButton extends StatelessWidget {
  const _ShareAsImageButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context).shareAsImage,
    onPressed: busy ? null : onPressed,
    icon: busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : const Icon(Icons.ios_share_rounded),
  );
}

/// Board title with the code chip under it.
class _RoomTitle extends StatelessWidget {
  const _RoomTitle({
    required this.board,
    required this.codeKey,
    required this.onDiagnostics,
  });

  final Board board;
  final Key codeKey;
  final VoidCallback onDiagnostics;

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
        _CodeChip(key: codeKey, board: board, onLongPress: onDiagnostics),
      ],
    );
  }
}

/// The board code; tapping it copies the code. Long-pressing it opens the
/// hidden diagnostics sheet (not announced: it is for testing).
class _CodeChip extends StatelessWidget {
  const _CodeChip({super.key, required this.board, required this.onLongPress});

  final Board board;
  final VoidCallback onLongPress;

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
          onLongPress: onLongPress,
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
    final deleted = failure == BoardFailure.boardDeleted;
    final gone =
        deleted ||
        failure == BoardFailure.boardNotFound ||
        failure == BoardFailure.notAMember;

    return PlaceholderView(
      icon: gone ? Icons.door_back_door_outlined : Icons.cloud_off_rounded,
      title: deleted ? l10n.roomDeletedTitle : l10n.roomLoadError,
      message: switch (failure) {
        _ when deleted => l10n.roomDeletedMessage,
        _ when gone => l10n.roomNotFound,
        _ => l10n.boardFailureMessage(failure),
      },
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
  const _RoomBody({
    required this.room,
    required this.session,
    required this.live,
    required this.online,
    required this.challenge,
    required this.challengeTips,
    required this.voice,
    required this.onOpenVoicePanel,
    required this.votes,
    required this.readOnly,
    required this.toolsKey,
    required this.scrapbook,
    required this.images,
    required this.scrapbookActions,
    required this.preparingPhoto,
    required this.deletionBanner,
  });

  final BoardRoom room;
  final BoardCanvasSession session;
  final BoardLiveSession? live;

  /// Members in the room now; null for a finished board opened later.
  final Set<String>? online;
  final ChallengeSession? challenge;
  final ChallengeTipTargets challengeTips;
  final VoiceController? voice;
  final VoidCallback onOpenVoicePanel;
  final Set<String>? votes;
  final bool readOnly;
  final Key toolsKey;
  final ScrapbookSession? scrapbook;
  final ItemImages? images;
  final ScrapbookActions scrapbookActions;
  final bool preparingPhoto;

  /// While the members vote on deleting the board.
  final Widget? deletionBanner;

  @override
  Widget build(BuildContext context) {
    final votes = this.votes;
    return Column(
      children: [
        _MembersStrip(
          room: room,
          online: online,
          voice: voice,
          // Voice is for private rooms: public live rooms say so.
          voiceNote:
              !readOnly && room.board.visibility == BoardVisibility.public,
          onOpenVoicePanel: onOpenVoicePanel,
          // Votes of members who are still members.
          votes: votes == null
              ? 0
              : room.members.where((m) => votes.contains(m.userId)).length,
        ),
        ?deletionBanner,
        // Only free boards are opened with an idea.
        if (room.board.type == BoardType.free)
          BoardIdeaBar(boardId: room.board.id),
        if (room.board.type == BoardType.challenge)
          Expanded(
            child: switch (challenge) {
              final challenge? => ChallengeRoomView(
                session: challenge,
                isPrivate: room.board.visibility == BoardVisibility.private,
                voice: voice,
                tips: challengeTips,
              ),
              // Closed a moment ago, on the way home.
              null => const SizedBox.shrink(),
            },
          )
        else ...[
          Expanded(
            child: _CanvasArea(
              session: session,
              live: live,
              voice: voice,
              readOnly: readOnly,
              scrapbook: scrapbook,
              images: images,
              members: room.members,
            ),
          ),
          if (room.board.type == BoardType.free && room.board.isFinished)
            BottomActionBar(
              child: SizedBox(
                width: double.infinity,
                child: PublishWorkButton(
                  work: WorkRef.board(room.board.id),
                  prominent: true,
                ),
              ),
            ),
          if (!readOnly)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: switch (scrapbook) {
                null => CanvasTools(key: toolsKey, controller: session.canvas),
                final scrapbook => ScrapbookTools(
                  key: toolsKey,
                  session: scrapbook,
                  controller: session.canvas,
                  actions: scrapbookActions,
                  preparing: preparingPhoto,
                ),
              },
            ),
        ],
      ],
    );
  }
}

/// Members of the room, under the top bar, with who is in the room now,
/// who is talking, and the finish votes. In private live rooms the voice
/// controls take the rest of the row; public ones say voice is for
/// private rooms.
class _MembersStrip extends StatelessWidget {
  const _MembersStrip({
    required this.room,
    required this.online,
    required this.voice,
    required this.voiceNote,
    required this.onOpenVoicePanel,
    required this.votes,
  });

  final BoardRoom room;

  /// Members in the room now; null when presence is not known (a finished
  /// board opened later).
  final Set<String>? online;
  final VoiceController? voice;
  final bool voiceNote;
  final VoidCallback onOpenVoicePanel;
  final int votes;

  static const double avatarSize = 36;

  /// The avatars with their frames, which reach 8 beyond them on each side.
  static const double height = 54;

  @override
  Widget build(BuildContext context) {
    final voice = this.voice;
    if (voice == null) return _build(context, const {});
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) => _build(context, voice.speakingIds),
    );
  }

  Widget _build(BuildContext context, Set<String> speaking) {
    final l10n = AppLocalizations.of(context);
    final online = this.online;
    final voice = this.voice;
    // Next to the votes, what is at the end of the row keeps [least].
    Widget withVotes(Widget child, {required double least}) => Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: child,
              ),
            ),
            if (votes > 0) ...[
              const SizedBox(width: 8),
              FinishVoteChip(
                votes: votes,
                members: room.members.length,
                maxWidth: math.max(0, constraints.maxWidth - 8 - least),
              ),
            ],
          ],
        ),
      ),
    );
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            for (final member in room.members)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 11),
                child: MemberAvatar(
                  member: member,
                  size: avatarSize,
                  online: online?.contains(member.userId),
                  speaking: speaking.contains(member.userId),
                  onTap: () => showMemberProfile(context, member),
                ),
              ),
            if (voice != null)
              // The seats are plain to see from the avatars: voice gets the
              // room, next to the votes while members vote.
              withVotes(
                VoiceStrip(voice: voice, onOpenPanel: onOpenVoicePanel),
                least: VoiceStrip.widthFor(2),
              )
            else if (voiceNote)
              // Like voice in private rooms, the note has the seats' place.
              withVotes(const PublicVoiceNote(), least: 34)
            else ...[
              const Spacer(),
              // While members vote, the votes matter more than the seats.
              if (votes > 0)
                FinishVoteChip(votes: votes, members: room.members.length)
              else
                PillLabel(
                  text: l10n.boardSeats(
                    room.members.length,
                    room.board.maxPlayers,
                  ),
                  icon: Icons.group_outlined,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CanvasArea extends StatelessWidget {
  const _CanvasArea({
    required this.session,
    required this.live,
    required this.voice,
    required this.readOnly,
    required this.scrapbook,
    required this.images,
    required this.members,
  });

  final BoardCanvasSession session;
  final BoardLiveSession? live;
  final VoiceController? voice;
  final bool readOnly;
  final ScrapbookSession? scrapbook;
  final ItemImages? images;
  final List<BoardMember> members;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final live = this.live;
    final scrapbook = this.scrapbook;
    final images = this.images;

    return CanvasLoadView(
      session: session,
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: DrawingCanvas(
              controller: session.canvas,
              semanticLabel: l10n.canvasLabel,
              cover: scrapbook != null && images != null
                  ? ItemsCover(scrapbook, images)
                  : null,
            ),
          ),
          if (scrapbook != null && images != null)
            Positioned.fill(
              child: ItemsLayer(
                session: scrapbook,
                images: images,
                controller: session.canvas,
                members: members,
              ),
            ),
          if (live != null)
            Positioned.fill(
              child: RemoteCursorsLayer(
                session: live,
                controller: session.canvas,
              ),
            ),
          PositionedDirectional(
            top: 8,
            start: 0,
            end: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (readOnly)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: BoardFinishedBanner(),
                  ),
                if (live?.status == LiveStatus.reconnecting)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: LiveReconnectingPill(),
                  ),
                if (voice case final voice?) VoiceStatusNotice(voice: voice),
                if (!readOnly && session.showDraftBanner)
                  DraftBanner(onDismiss: session.dismissDraftBanner),
                if (scrapbook != null &&
                    scrapbook.loadState == ItemsLoadState.failed)
                  ItemsLoadFailedBanner(onRetry: scrapbook.load),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
