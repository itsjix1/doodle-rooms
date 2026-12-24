import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/application/board_canvas_session.dart';
import '../../canvas/application/canvas_controller.dart';
import '../../canvas/data/draft_store.dart';
import '../../canvas/data/strokes_repository.dart';
import '../../canvas/domain/stroke.dart';
import '../../live/application/board_live_session.dart';
import '../../live/data/board_channel.dart';
import '../../live/domain/live_protocol.dart';
import '../data/challenge_repository.dart';
import '../domain/challenge.dart';
import '../domain/server_clock.dart';
import 'round_channel.dart';

enum ChallengeLoadState { loading, ready, failed }

/// The drawings of a round that was revealed.
class RoundArt {
  const RoundArt.loading() : _strokes = const {}, failure = null, ready = false;

  const RoundArt.failed(BoardFailure this.failure)
    : _strokes = const {},
      ready = false;

  const RoundArt.ready(this._strokes) : failure = null, ready = true;

  final Map<String?, List<Stroke>> _strokes;
  final bool ready;
  final BoardFailure? failure;

  /// Strokes of a versus drawing, or of a team round's one drawing (null).
  List<Stroke> strokesOf(String? drawingId) => _strokes[drawingId] ?? const [];
}

/// A challenge board's room: which round is on, its ideas and votes, the
/// clock, the canvas to draw on, and the drawings after the reveal.
///
/// The server decides every step ([ChallengeRepository]); this only asks for
/// them and shows the result. States are ordered by round number and
/// revision, so an answer that arrives late never takes the room back.
///
/// - After a change, the others get a [RoundChangedMessage] over the live
///   channel. It says which state there is now; whoever has an older one reads
///   it from the server. So does everyone who joins or comes back, and now
///   and then ([pollInterval]) in case a message was lost.
/// - While a round is drawn it has a canvas ([canvas]). It saves itself:
///   all but the last [undoable] strokes shortly after they were drawn, the
///   rest when the time is over, when the app goes to the background and when
///   the room is left.
/// - In team mode a [BoardLiveSession] of that round's own ([live]) shows
///   everyone's strokes as they are drawn, with its gap repair. In versus
///   mode there is none: nothing that is drawn leaves this device other than
///   to be saved, and the others only hear that this user is drawing
///   ([drawingIds]).
/// - When the time is over, drawing stops at once and the last strokes are
///   saved within the server's grace period. Shortly after it every member's
///   app asks for the reveal; the first one gets it.
class ChallengeSession extends ChangeNotifier
    implements RoomLive, LocalStrokeListener {
  ChallengeSession({
    required this.boardId,
    required this.userId,
    required List<BoardMember> members,
    required this._repository,
    required this._drafts,
    required BoardChannelFactory channels,
    this._readOnly = false,
    this.onVotesChanged,
    this.onMembersStale,
    this.onMembershipDoubt,
    this.onBoardClosed,
    this.onFailure,
    this.undoable = 5,
    this.autosaveDelay = const Duration(milliseconds: 1500),
    this.retryDelay = const Duration(seconds: 3),
    this.pollInterval = const Duration(seconds: 30),
    this.presenceInterval = const Duration(seconds: 2),
    this.presenceTimeout = const Duration(seconds: 5),
    this.presenceGrace = const Duration(seconds: 10),
    math.Random? random,
    String Function()? newId,
  }) : _random = random ?? math.Random(),
       _newId = newId ?? const Uuid().v4 {
    _setMembers(members);
    if (_readOnly) {
      _status = LiveStatus.closed;
      unawaited(loadHistory());
    } else {
      _joinChannel(channels);
      unawaited(refresh());
    }
  }

  final String boardId;

  @override
  final String userId;

  final ChallengeRepository _repository;
  final DraftStore _drafts;

  /// Votes to finish the board, or its status, changed: read them again.
  final VoidCallback? onVotesChanged;

  /// The member list looks out of date: read it again and pass it to
  /// [updateMembers].
  final VoidCallback? onMembersStale;

  /// This user may not be a member any more: ask the server.
  final VoidCallback? onMembershipDoubt;

  /// The server says the board is closed: read it again.
  final VoidCallback? onBoardClosed;

  /// Strokes could not be saved, which nobody is waiting for.
  final void Function(BoardFailure failure)? onFailure;

  /// How many of the last strokes can still be undone.
  final int undoable;
  final Duration autosaveDelay;
  final Duration retryDelay;
  final Duration pollInterval;

  /// How often the others hear that this user is drawing in versus mode, and
  /// after how long they stop showing it.
  final Duration presenceInterval;
  final Duration presenceTimeout;

  /// How long the others are still shown in the room after this device
  /// lost the channel.
  final Duration presenceGrace;

  final math.Random _random;
  final String Function() _newId;

  bool _readOnly;
  bool _disposed = false;

  // --- What the room shows ---------------------------------------------------

  ChallengeLoadState _loadState = ChallengeLoadState.loading;
  ChallengeLoadState get loadState => _loadState;

  BoardFailure? _loadFailure;
  BoardFailure? get loadFailure => _loadFailure;

  ChallengeRound? _round;

  /// The current round.
  ChallengeRound? get round => _round;

  /// True for a finished board: only [history] can be looked at. The live
  /// channel may still be joined (see [finish]).
  bool get readOnly => _readOnly;

  final ServerClock _serverClock = ServerClock();

  /// The server's time now.
  DateTime get serverNow => _serverClock.now();

  final ValueNotifier<int?> _secondsLeft = ValueNotifier(null);

  /// Seconds until the round ends, rounded up; 0 once the time is over, null
  /// when nothing is being drawn.
  ValueListenable<int?> get secondsLeft => _secondsLeft;

  final ValueNotifier<Set<String>> _drawingIds = ValueNotifier(const {});

  /// Other members who are drawing right now, in versus mode.
  ValueListenable<Set<String>> get drawingIds => _drawingIds;

  BoardCanvasSession? _canvas;

  /// Where this user draws; null when no round is being drawn.
  BoardCanvasSession? get canvas => _canvas;

  BoardLiveSession? _live;

  /// The shared side of [canvas] in team mode.
  BoardLiveSession? get live => _live;

  String? _canvasRoundId;

  int _acting = 0;

  /// A change the user asked for is on its way.
  bool get isBusy => _acting > 0;

  bool get hasUnsaved => _canvas?.hasUnsaved ?? false;

  Map<String, BoardMember> _members = {};

  /// Everyone on the board; a round starts when all of them are ready.
  List<BoardMember> get members => _members.values.toList();

  /// Null for someone who left or was removed.
  BoardMember? memberOf(String? userId) => _members[userId];

  bool get isAdmin => _members[userId]?.isAdmin ?? false;

  // --- Reading the state -----------------------------------------------------

  bool _refreshing = false;
  bool _refreshAgain = false;
  Timer? _refreshTimer;

  /// Reads the current round from the server.
  Future<void> refresh() async {
    if (_disposed || _readOnly) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    _refreshTimer?.cancel();
    if (_loadState == ChallengeLoadState.failed) {
      _loadState = ChallengeLoadState.loading;
      notifyListeners();
    }
    var next = pollInterval;
    try {
      do {
        _refreshAgain = false;
        final sentAt = clock.now();
        final snapshot = await _repository.fetchState(boardId);
        if (_disposed || _readOnly) return;
        _apply(snapshot, sentAt);
      } while (_refreshAgain);
    } on BoardFailureException catch (error) {
      if (_disposed || _readOnly) return;
      next = retryDelay;
      if (_round == null) {
        _loadState = ChallengeLoadState.failed;
        _loadFailure = error.failure;
        notifyListeners();
      }
      if (error.failure == BoardFailure.notAMember) onMembershipDoubt?.call();
    } finally {
      _refreshing = false;
      if (!_disposed && !_readOnly) {
        _refreshTimer = Timer(next, () => unawaited(refresh()));
      }
    }
  }

  /// Takes over [snapshot], unless the room already shows a later state.
  void _apply(ChallengeSnapshot snapshot, DateTime sentAt) {
    if (_readOnly) return;
    _serverClock.addSample(
      serverNow: snapshot.serverNow,
      sentAt: sentAt,
      receivedAt: clock.now(),
    );
    final round = snapshot.round;
    if (round == null) {
      _loadState = ChallengeLoadState.failed;
      _loadFailure = BoardFailure.unknown;
      notifyListeners();
      return;
    }
    final current = _round;
    if (current == null || round.isAtLeast(current.number, current.revision)) {
      if (current?.id != round.id) _setDrawing(const {});
      _round = round;
      if (current == null) _dropOldDrafts(round);
    }
    _loadState = ChallengeLoadState.ready;
    _loadFailure = null;
    _syncRound();
    notifyListeners();
  }

  /// Opens or closes the canvas, and sets the clock, as the round asks for.
  void _syncRound() {
    final round = _round;
    if (round == null) return;
    final drawing = round.phase == ChallengePhase.drawing;
    if (_canvas != null && (!drawing || _canvasRoundId != round.id)) {
      _closeCanvas();
    }
    if (drawing && _canvas == null) _openCanvas(round);
    _tick();
    if (round.phase == ChallengePhase.reveal) unawaited(loadArt(round));
  }

  // --- The clock ---------------------------------------------------------------

  Timer? _tickTimer;
  Timer? _revealTimer;

  /// Drawing was stopped because the time is over.
  bool _timeOver = false;

  void _tick() {
    _tickTimer?.cancel();
    _revealTimer?.cancel();
    final endsAt = _round?.endsAt;
    final canvas = _canvas;
    if (_disposed || canvas == null || endsAt == null) {
      _timeOver = false;
      _secondsLeft.value = null;
      return;
    }
    final left = endsAt.difference(serverNow);
    if (left > Duration.zero) {
      // Also after an extension that arrived at the last moment.
      _timeOver = false;
      canvas.locked = false;
      final seconds = (left.inMilliseconds / 1000).ceil();
      _secondsLeft.value = seconds;
      final toNext = left.inMilliseconds - (seconds - 1) * 1000;
      _tickTimer = Timer(Duration(milliseconds: math.max(toNext, 1)), _tick);
      return;
    }
    _secondsLeft.value = 0;
    if (!_timeOver) {
      _timeOver = true;
      canvas.locked = true;
      unawaited(_saveLastStrokes());
    }
    _scheduleReveal(
      left + kChallengeSaveGrace + const Duration(milliseconds: 200),
    );
  }

  /// Not all at the same moment: the first one is enough.
  void _scheduleReveal(Duration delay) {
    final wait = delay.isNegative ? Duration.zero : delay;
    _revealTimer?.cancel();
    _revealTimer = Timer(
      wait + Duration(milliseconds: _random.nextInt(500)),
      () => unawaited(_reveal()),
    );
  }

  bool _revealing = false;

  Future<void> _reveal() async {
    final round = _round;
    if (_disposed || _revealing || _canvas == null || round == null) return;
    _revealing = true;
    final sentAt = clock.now();
    try {
      final snapshot = await _repository.reveal(round.id);
      if (_disposed) return;
      _apply(snapshot, sentAt);
      _announce(RoundChange.round);
    } on BoardFailureException catch (error) {
      if (_disposed) return;
      _handleFailure(error.failure);
      // Not over yet after all (more time, or this clock was ahead), or no
      // connection.
      if (_canvas != null) _scheduleReveal(const Duration(seconds: 1));
    } finally {
      _revealing = false;
    }
  }

  // --- The canvas --------------------------------------------------------------

  Timer? _autosaveTimer;
  bool _autosaving = false;

  /// The server does not take more strokes: no use in trying again.
  bool _saveRefused = false;

  /// Strokes that were still on this device when their round was closed, by
  /// round id.
  final Map<String, Set<String>> _unsavedAtEnd = {};

  String _draftId(ChallengeRound round) => '${boardId}_${round.id}';

  /// Strokes that were never saved in an earlier round are of no use now.
  void _dropOldDrafts(ChallengeRound round) {
    final keep = round.phase == ChallengePhase.drawing
        ? draftKey(userId: userId, boardId: _draftId(round))
        : null;
    _drafts
        .clearOthers(
          draftKey(userId: userId, boardId: '${boardId}_'),
          keep: keep,
        )
        .ignore();
  }

  void _openCanvas(ChallengeRound round) {
    final strokes = RoundStrokes(_repository, round.id);
    final session = _canvas = BoardCanvasSession(
      boardId: boardId,
      userId: userId,
      strokes: strokes,
      drafts: _drafts,
      draftId: _draftId(round),
    )..addListener(_onCanvasChanged);
    _canvasRoundId = round.id;
    _saveRefused = false;
    unawaited(session.load());

    if (round.isVersus) {
      // Only to say that this user is drawing, never what.
      session.canvas.strokeListener = this;
      return;
    }
    final me = _members[userId];
    final channel = _channel;
    if (me == null || channel == null) return;
    _live = BoardLiveSession(
      boardId: boardId,
      me: me,
      members: members,
      canvasSession: session,
      strokes: strokes,
      channels: ({required boardId, required userId}) =>
          channel.round(round.id),
      onMembersStale: onMembersStale,
      random: _random,
    );
  }

  /// The round is over (or the board is): nothing more can be saved.
  void _closeCanvas() {
    final session = _canvas;
    final roundId = _canvasRoundId;
    if (session == null || roundId == null) return;
    _detachCanvas();
    if (session.hasUnsaved && !_readOnly) {
      _unsavedAtEnd[roundId] = {
        for (final s in session.canvas.document.unsaved) s.id,
      };
    }
    session
      ..finish()
      ..dispose();
  }

  void _detachCanvas() {
    _canvas?.removeListener(_onCanvasChanged);
    _canvas = null;
    _canvasRoundId = null;
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    _live?.dispose();
    _live = null;
  }

  void _onCanvasChanged() {
    final session = _canvas;
    if (session == null) return;
    if (session.unsavedCount > undoable &&
        !_saveRefused &&
        !_autosaving &&
        _autosaveTimer == null) {
      _autosaveTimer = Timer(autosaveDelay, () => unawaited(_autosave()));
    }
    notifyListeners();
  }

  Future<void> _autosave() async {
    _autosaveTimer = null;
    final session = _canvas;
    if (_disposed || session == null || _autosaving) return;
    _autosaving = true;
    final failure = await session.save(keepLast: undoable);
    _autosaving = false;
    if (_disposed || !identical(session, _canvas)) return;
    switch (failure) {
      case null:
        // Whatever was drawn while it was saving.
        _onCanvasChanged();
      case BoardFailure.network || BoardFailure.unknown:
        _autosaveTimer ??= Timer(retryDelay, () => unawaited(_autosave()));
      case BoardFailure.strokeLimit ||
          BoardFailure.invalidDrawing ||
          BoardFailure.brushLocked:
        _saveRefused = true;
        onFailure?.call(failure);
      case _:
        _saveRefused = true;
        _handleFailure(failure);
    }
  }

  /// Saves every stroke now. Null when nothing is left to save.
  Future<BoardFailure?> saveNow() async => _canvas?.save();

  /// The time is over: tries until everything is saved, as long as the server
  /// takes it.
  Future<void> _saveLastStrokes() async {
    final session = _canvas;
    while (!_disposed && session != null && identical(session, _canvas)) {
      final failure = await session.save();
      if (failure == null || !_timeOver) return;
      if (failure != BoardFailure.network && failure != BoardFailure.unknown) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  // --- LocalStrokeListener (versus mode) ---------------------------------------

  DateTime? _lastBeat;

  void _beat() {
    final round = _round;
    final now = clock.now();
    final last = _lastBeat;
    if (round == null || !round.isVersus) return;
    if (last != null && now.difference(last).abs() < presenceInterval) return;
    _lastBeat = now;
    _send(DrawingPresenceMessage(round.number));
  }

  @override
  void localStrokeStarted(ActiveStroke stroke) => _beat();

  @override
  void localStrokePointsAdded(ActiveStroke stroke) => _beat();

  /// Nothing is heard of a shape before this.
  @override
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces) => _beat();

  @override
  void localStrokeCancelled(String id) {}

  // --- What the user can do ----------------------------------------------------
  // Each returns null, or why it did not work.

  Future<BoardFailure?> addCard({PromptMood? mood}) {
    final id = _newId();
    return _act(
      RoundChange.candidateAdded,
      (round) =>
          _repository.addCandidate(round.id, candidateId: id, mood: mood),
    );
  }

  Future<BoardFailure?> addOwnIdea(String text) {
    final id = _newId();
    return _act(
      RoundChange.candidateAdded,
      (round) => _repository.addCandidate(
        round.id,
        candidateId: id,
        ownText: normalizeIdea(text),
      ),
    );
  }

  Future<BoardFailure?> vote(String candidateId) => _act(
    RoundChange.votes,
    (round) => _repository.vote(round.id, candidateId),
  );

  Future<BoardFailure?> setReady({required bool ready}) => _act(
    RoundChange.ready,
    (round) => _repository.setReady(round.id, ready: ready),
  );

  Future<BoardFailure?> setOptions(ChallengeOptions options) => _act(
    RoundChange.round,
    (round) => _repository.setOptions(round.id, options),
  );

  Future<BoardFailure?> start() =>
      _act(RoundChange.round, (round) => _repository.start(round.id));

  Future<BoardFailure?> voteExtension() => _act(
    RoundChange.extensionVote,
    (round) => _repository.voteExtension(round.id),
  );

  Future<BoardFailure?> giveBadge(String drawingId, ChallengeBadge badge) =>
      _act(
        RoundChange.badgeGiven,
        (round) =>
            _repository.giveBadge(round.id, drawingId: drawingId, badge: badge),
      );

  Future<BoardFailure?> nextRound(ChallengeOptions options) => _act(
    RoundChange.round,
    (round) => _repository.nextRound(
      boardId,
      afterNumber: round.number,
      options: options,
    ),
  );

  Future<BoardFailure?> _act(
    RoundChange change,
    Future<ChallengeSnapshot> Function(ChallengeRound round) call,
  ) async {
    final round = _round;
    if (round == null || _readOnly || _disposed) {
      return BoardFailure.boardClosed;
    }
    _acting++;
    notifyListeners();
    try {
      for (var attempt = 0; ; attempt++) {
        final sentAt = clock.now();
        try {
          final snapshot = await call(round);
          if (_disposed) return null;
          _apply(snapshot, sentAt);
          _announce(change);
          return null;
        } on BoardFailureException catch (error) {
          if (_disposed) return error.failure;
          // Only the answer may have been lost: the server ignores a change
          // it already made.
          if (error.failure == BoardFailure.network && attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 600));
            if (_disposed) return error.failure;
            continue;
          }
          _handleFailure(error.failure);
          return error.failure;
        }
      }
    } finally {
      _acting--;
      if (!_disposed) notifyListeners();
    }
  }

  void _handleFailure(BoardFailure failure) {
    switch (failure) {
      case BoardFailure.network:
        break;
      case BoardFailure.notAMember:
        onMembershipDoubt?.call();
      case BoardFailure.boardClosed:
        onBoardClosed?.call();
      case _:
        // What the user saw was out of date.
        unawaited(refresh());
    }
  }

  // --- Drawings and earlier rounds ---------------------------------------------

  final Map<String, RoundArt> _art = {};

  /// The drawings of a revealed round; null before [loadArt].
  RoundArt? artOf(String roundId) => _art[roundId];

  /// Loads the drawings of [round], unless they are already here.
  Future<void> loadArt(ChallengeRound round) async {
    final existing = _art[round.id];
    if (_disposed || (existing != null && existing.failure == null)) return;
    _art[round.id] = const RoundArt.loading();
    if (existing != null) notifyListeners();

    // Someone's last strokes may still be on their way.
    if (round.endsAt case final endsAt? when !_readOnly) {
      final wait = endsAt.add(kChallengeSaveGrace).difference(serverNow);
      // Longer: the round was cut short, and takes no strokes any more.
      if (wait > Duration.zero && wait <= kChallengeSaveGrace) {
        await Future<void>.delayed(wait);
        if (_disposed) return;
      }
    }
    try {
      final strokes = <String?, List<Stroke>>{};
      final ids = <String>{};
      var afterSeq = 0;
      while (true) {
        final page = await _repository.fetchRoundStrokes(
          round.id,
          afterSeq: afterSeq,
        );
        if (_disposed) return;
        for (final (:stroke, :drawingId) in page) {
          strokes.putIfAbsent(drawingId, () => []).add(stroke);
          ids.add(stroke.id);
        }
        if (page.length < kStrokesPageSize) break;
        afterSeq = page.last.stroke.seq!;
      }
      _art[round.id] = RoundArt.ready({
        for (final MapEntry(:key, :value) in strokes.entries)
          key: inPaintOrder(value),
      });
      final unsaved = _unsavedAtEnd.remove(round.id);
      if (unsaved != null && !ids.containsAll(unsaved)) {
        onFailure?.call(BoardFailure.roundTimeOver);
      }
    } on BoardFailureException catch (error) {
      if (_disposed) return;
      _art[round.id] = RoundArt.failed(error.failure);
    }
    notifyListeners();
  }

  List<ChallengeRound>? _history;
  BoardFailure? _historyFailure;
  bool _historyLoading = false;

  /// Every round that was drawn, first one first; null before [loadHistory].
  List<ChallengeRound>? get history => _history;
  BoardFailure? get historyFailure => _historyFailure;

  Future<void> loadHistory() async {
    if (_historyLoading || _disposed) return;
    _historyLoading = true;
    if (_historyFailure != null) {
      _historyFailure = null;
      notifyListeners();
    }
    try {
      final rounds = await _repository.fetchHistory(boardId);
      if (_disposed) return;
      _history = rounds;
    } on BoardFailureException catch (error) {
      if (_disposed) return;
      _historyFailure = error.failure;
    } finally {
      _historyLoading = false;
    }
    notifyListeners();
  }

  // --- The live channel --------------------------------------------------------

  ChallengeChannel? _channel;
  LiveStatus _status = LiveStatus.connecting;
  bool _joinedBefore = false;
  Timer? _presenceLost;

  /// A change was made here while nobody could be told.
  bool _unannounced = false;
  Set<String> _present = {};

  @override
  LiveStatus get status => _status;

  @override
  Set<String> get onlineUserIds => {
    for (final id in _present)
      if (_members.containsKey(id)) id,
    userId,
  };

  void _joinChannel(BoardChannelFactory channels) {
    final me = _members[userId];
    final channel = _channel = ChallengeChannel(
      channels(boardId: boardId, userId: userId),
    );
    channel.join(
      BoardChannelHandlers(
        onStatus: _onStatus,
        onBroadcast: _onBroadcast,
        onPresence: _onPresence,
      ),
      {
        'user_id': userId,
        if (me != null) ...{
          'display_name': me.displayName,
          'avatar_color': colorToHex(me.avatarColor),
        },
        ...kLivePresence,
      },
    );
  }

  void _onStatus(bool joined) {
    if (_disposed || _channel == null) return;
    if (!joined || _joinedBefore) onMembershipDoubt?.call();
    _status = joined ? LiveStatus.connected : LiveStatus.reconnecting;
    if (!joined) {
      _presenceLost ??= Timer(presenceGrace, () {
        _presenceLost = null;
        if (_disposed || _status == LiveStatus.connected) return;
        _present = {};
        notifyListeners();
      });
    }
    if (joined) {
      _presenceLost?.cancel();
      _presenceLost = null;
      _joinedBefore = true;
      if (_unannounced && !_readOnly) _announce(RoundChange.round);
      unawaited(refresh());
    }
    notifyListeners();
  }

  bool _send(LiveMessage message) {
    final channel = _channel;
    if (channel == null || _status != LiveStatus.connected) return false;
    final envelope = LiveEnvelope(userId, message);
    unawaited(channel.send(envelope.event, envelope.toPayload()));
    return true;
  }

  void _announce(RoundChange change) {
    final round = _round;
    if (round == null) return;
    _unannounced = !_send(
      RoundChangedMessage(
        change,
        number: round.number,
        revision: round.revision,
      ),
    );
  }

  @override
  void sendVoteChanged() => _send(const VoteChangedMessage());

  @override
  void sendMemberRemoved(String memberId) =>
      _send(MemberRemovedMessage(memberId));

  @override
  void setAway(bool away) {
    if (_disposed) return;
    unawaited(_channel?.setTracked(!away));
  }

  void _onBroadcast(String event, Map<String, dynamic> payload) {
    if (_disposed || _channel == null) return;
    final envelope = LiveEnvelope.decode(event, payload);
    if (envelope == null) return;
    final LiveEnvelope(:sender, :message) = envelope;
    if (!_members.containsKey(sender)) {
      // Maybe someone who just joined.
      onMembersStale?.call();
      return;
    }
    switch (message) {
      // Also from this user's other device.
      case RoundChangedMessage(:final number, :final revision):
        if (!(_round?.isAtLeast(number, revision) ?? false)) {
          unawaited(refresh());
        }
      case DrawingPresenceMessage(:final number):
        final round = _round;
        if (sender != userId &&
            !_readOnly &&
            round != null &&
            round.number == number &&
            round.isVersus &&
            round.phase == ChallengePhase.drawing) {
          _markDrawing(sender);
        }
      case VoteChangedMessage():
        onVotesChanged?.call();
      case MemberRemovedMessage(:final memberId):
        if (memberId == userId) {
          onMembershipDoubt?.call();
        } else {
          onMembersStale?.call();
        }
      case _:
        // Strokes without a round: from an app that has no challenges.
        break;
    }
  }

  void _onPresence(List<Map<String, dynamic>> presences) {
    if (_disposed || _channel == null) return;
    final present = <String>{
      for (final p in presences)
        if (p['user_id'] case final String id
            when id.isNotEmpty && id.length <= 64 && id != userId)
          id,
    };
    final left = _present.difference(present);
    _present = present;
    if (left.isNotEmpty || present.any((id) => !_members.containsKey(id))) {
      onMembersStale?.call();
    }
    if (left.isNotEmpty) {
      // They may have left the board, and their votes with them.
      onVotesChanged?.call();
      _setDrawing(_drawingIds.value.difference(left));
    }
    notifyListeners();
  }

  final Map<String, Timer> _drawingTimers = {};

  void _markDrawing(String userId) {
    _drawingTimers[userId]?.cancel();
    _drawingTimers[userId] = Timer(
      presenceTimeout,
      () => _setDrawing({..._drawingIds.value}..remove(userId)),
    );
    _setDrawing({..._drawingIds.value, userId});
  }

  void _setDrawing(Set<String> ids) {
    _drawingTimers.removeWhere((id, timer) {
      if (ids.contains(id)) return false;
      timer.cancel();
      return true;
    });
    if (!setEquals(ids, _drawingIds.value)) _drawingIds.value = ids;
  }

  // --- Members and lifecycle ---------------------------------------------------

  void _setMembers(List<BoardMember> members) {
    _members = {for (final m in members) m.userId: m};
  }

  @override
  void updateMembers(List<BoardMember> members) {
    if (_disposed) return;
    final before = _members.keys.toSet();
    _setMembers(members);
    final ids = _members.keys.toSet();
    if (!setEquals(before, ids)) {
      _setDrawing(_drawingIds.value.intersection(ids));
      // Whoever left may have been the last one who was not ready.
      unawaited(refresh());
    }
    _live?.updateMembers(members);
    notifyListeners();
  }

  /// The app came back to the front: timers stood still, and anything may
  /// have happened.
  void appResumed() {
    if (_disposed || _readOnly) return;
    _tick();
    unawaited(refresh());
  }

  /// The app may be ended any moment.
  void appPaused() {
    unawaited(_canvas?.flushDraft());
    unawaited(saveNow());
  }

  /// The board finished or expired while the room was open. With
  /// [stayLive], the members are still in the room together: the live
  /// channel stays joined and presence goes on.
  void finish({bool stayLive = false}) {
    if (_readOnly || _disposed) return;
    _readOnly = true;
    _closeCanvas();
    _stopRounds();
    if (!stayLive) _leaveChannel();
    unawaited(loadHistory());
    notifyListeners();
  }

  void _stopRounds() {
    _refreshTimer?.cancel();
    _tickTimer?.cancel();
    _revealTimer?.cancel();
    _setDrawing(const {});
    _secondsLeft.value = null;
  }

  void _leaveChannel() {
    _presenceLost?.cancel();
    final channel = _channel;
    _channel = null;
    _status = LiveStatus.closed;
    if (channel != null) unawaited(channel.close());
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    // What could not be saved yet stays as a draft for when the user comes
    // back in time.
    final canvas = _canvas;
    _detachCanvas();
    canvas?.dispose();
    _stopRounds();
    _leaveChannel();
    _secondsLeft.dispose();
    _drawingIds.dispose();
    super.dispose();
  }
}
