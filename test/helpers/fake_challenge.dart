import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/data/challenge_repository.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';

import 'fake_strokes_repository.dart' show saveLikeServer;

class _Candidate {
  _Candidate(this.id, this.authorId, this.mood, this.text, {this.own = false});

  final String id;
  final String? authorId;
  final PromptMood? mood;
  final String text;
  final bool own;
}

class _Drawing {
  _Drawing(this.id, this.authorId);

  final String id;
  final String authorId;
  final List<GivenBadge> badges = [];
}

class _Round {
  _Round(this.id, this.number, this.options);

  final String id;
  final int number;
  ChallengeOptions options;
  ChallengePhase phase = ChallengePhase.picking;
  String? candidateId;
  DateTime? startedAt;
  DateTime? endsAt;
  bool extended = false;
  int revision = 1;
  final List<_Candidate> candidates = [];
  final Map<String, String> votes = {};
  final Set<String> ready = {};
  final Set<String> extensionVotes = {};
  final List<_Drawing> drawings = [];
  final List<({String authorId, String? drawingId, Stroke stroke})> strokes =
      [];

  ChallengeRound snapshot() => ChallengeRound(
    id: id,
    number: number,
    mode: options.mode,
    minutes: options.minutes,
    phase: phase,
    revision: revision,
    candidateId: candidateId,
    startedAt: startedAt,
    endsAt: endsAt,
    extended: extended,
    candidates: [
      for (final c in candidates)
        ChallengeCandidate(
          id: c.id,
          authorId: c.authorId,
          mood: c.mood,
          textAr: c.own ? '' : 'فكرة ${c.text}',
          textEn: c.own ? '' : 'Idea ${c.text}',
          ownText: c.own ? c.text : null,
          votes: {
            for (final MapEntry(:key, :value) in votes.entries)
              if (value == c.id) key,
          },
        ),
    ],
    ready: Set.of(ready),
    extensionVotes: Set.of(extensionVotes),
    drawings: [
      for (final d in drawings)
        ChallengeDrawing(
          id: d.id,
          authorId: d.authorId,
          badges: List.of(d.badges),
        ),
    ],
  );
}

/// One challenge board on an in-memory server with the rules of
/// `supabase/migrations/*_challenge_*.sql`.
class FakeChallengeBoard {
  FakeChallengeBoard(
    this._server, {
    required this.id,
    required this.members,
    required this.admins,
    required ChallengeOptions options,
    this.isPrivate = true,
  }) {
    _open(1, options);
  }

  final FakeChallengeServer _server;
  final String id;
  final Set<String> Function() members;
  final Set<String> Function() admins;
  final bool isPrivate;
  bool closed = false;
  final List<_Round> _rounds = [];

  _Round get _current => _rounds.last;
  ChallengeRound get round => _current.snapshot();
  List<ChallengeRound> get rounds => [for (final r in _rounds) r.snapshot()];

  /// Every stroke saved in round [number].
  List<Stroke> strokesOf(int number, {String? authorId}) => [
    for (final s in _rounds[number - 1].strokes)
      if (authorId == null || s.authorId == authorId) s.stroke,
  ];

  void _open(int number, ChallengeOptions options) {
    final round = _Round('${_server._id('round')}-of-$id', number, options);
    _rounds.add(round);
    _addCard(round, _server._id('card'), null, null);
  }

  void _addCard(_Round round, String id, String? authorId, PromptMood? mood) {
    final cardMood =
        mood ?? PromptMood.values[_server._nextId % PromptMood.values.length];
    round.candidates.add(
      _Candidate(id, authorId, cardMood, '${_server._nextId++}'),
    );
  }

  void _begin(_Round round) {
    round
      ..candidateId = round.snapshot().prompt!.id
      ..phase = ChallengePhase.drawing
      ..startedAt = _server.now
      ..endsAt = _server.now.add(Duration(minutes: round.options.minutes));
  }

  void _count() {
    final round = _current;
    final count = members().length;
    if (round.phase == ChallengePhase.picking) {
      if (count >= 2 &&
          round.ready.length >= count &&
          round.candidates.isNotEmpty) {
        _begin(round);
      }
    } else if (round.phase == ChallengePhase.drawing &&
        round.options.mode == ChallengeMode.team &&
        !round.extended &&
        _server.now.isBefore(round.endsAt!) &&
        round.extensionVotes.length * 2 > count) {
      round
        ..extended = true
        ..endsAt = round.endsAt!.add(const Duration(minutes: 5));
    }
  }

  /// Somebody left: their votes go with them.
  void memberLeft(String userId) {
    for (final round in _rounds) {
      round.votes.remove(userId);
      round.ready.remove(userId);
      round.extensionVotes.remove(userId);
    }
    if (closed) return;
    _count();
    _current.revision++;
  }

  /// The board finished or expired.
  void close() {
    if (closed) return;
    closed = true;
    _current
      ..phase = ChallengePhase.done
      ..revision += 1;
  }

  /// Lets the clock of the current round run out, all but [left].
  void endIn(Duration left) => _current.endsAt = _server.now.add(left);

  // --- What tests let the other members do -------------------------------------

  /// Another member saves [strokes] in the current round.
  void seedStrokes(String userId, List<Stroke> strokes) =>
      _save(_current, userId, strokes);

  SavedStrokes _save(_Round round, String userId, List<Stroke> strokes) {
    String? drawingId;
    if (round.options.mode == ChallengeMode.versus) {
      var drawing = round.drawings
          .where((d) => d.authorId == userId)
          .firstOrNull;
      if (drawing == null) {
        drawing = _Drawing(_server._id('drawing'), userId);
        round.drawings.add(drawing);
        round.revision++;
      }
      drawingId = drawing.id;
    }
    // Every drawing of a versus round has an order of its own.
    final canvas = [
      for (final s in round.strokes)
        if (s.drawingId == drawingId) s.stroke,
    ];
    final before = canvas.length;
    final result = saveLikeServer(canvas, strokes, () => _server._nextSeq++);
    for (final stroke in canvas.skip(before)) {
      round.strokes.add((
        authorId: userId,
        drawingId: drawingId,
        stroke: stroke,
      ));
    }
    return result;
  }
}

class FakeChallengeServer {
  FakeChallengeServer({this.clockOffset = Duration.zero});

  /// How far the server's clock is ahead of the device's.
  Duration clockOffset;

  /// How long a request (one way) takes; none by default.
  Duration Function()? latency;

  /// Requests fail, and answers get lost, when this says so.
  bool Function()? dropsMessage;

  /// The next calls fail with these, before doing anything.
  final List<BoardFailure> failures = [];

  /// Names of the calls so far.
  final List<String> calls = [];

  final Map<String, FakeChallengeBoard> boards = {};
  int _nextId = 1;
  int _nextSeq = 1;

  DateTime get now => clock.now().toUtc().add(clockOffset);

  String _id(String kind) => '$kind-${_nextId++}';

  FakeChallengeBoard addBoard(
    String id, {
    required Set<String> Function() members,
    Set<String> Function()? admins,
    ChallengeOptions options = const ChallengeOptions(),
    bool isPrivate = true,
  }) => boards[id] = FakeChallengeBoard(
    this,
    id: id,
    members: members,
    admins: admins ?? () => {members().first},
    options: options,
    isPrivate: isPrivate,
  );

  ChallengeRepository as(String userId) => _FakeRepository(this, userId);
}

class _FakeRepository implements ChallengeRepository {
  _FakeRepository(this._server, this.userId);

  final FakeChallengeServer _server;
  final String userId;

  static Never _fail(BoardFailure failure) =>
      throw BoardFailureException(failure);

  Future<void> _travel() async {
    final latency = _server.latency?.call();
    if (latency != null) await Future<void>.delayed(latency);
    if (_server.dropsMessage?.call() ?? false) _fail(BoardFailure.network);
  }

  Future<T> _call<T>(String name, T Function() body) async {
    _server.calls.add(name);
    await _travel();
    if (_server.failures.isNotEmpty) _fail(_server.failures.removeAt(0));
    final result = body();
    await _travel();
    return result;
  }

  FakeChallengeBoard _board(String boardId) {
    final board = _server.boards[boardId];
    if (board == null || !board.members().contains(userId)) {
      _fail(BoardFailure.notAMember);
    }
    return board;
  }

  (FakeChallengeBoard, _Round) _find(String roundId) {
    for (final board in _server.boards.values) {
      for (final round in board._rounds) {
        if (round.id == roundId) return (_board(board.id), round);
      }
    }
    _fail(BoardFailure.notAMember);
  }

  Future<ChallengeSnapshot> _change(
    String name,
    String roundId,
    void Function(FakeChallengeBoard board, _Round round) body, {
    bool admin = false,
  }) => _call(name, () {
    final (board, round) = _find(roundId);
    if (board.closed) _fail(BoardFailure.boardClosed);
    if (admin && !board.admins().contains(userId)) _fail(BoardFailure.notAdmin);
    body(board, round);
    return _snapshot(board);
  });

  ChallengeSnapshot _snapshot(FakeChallengeBoard board) => ChallengeSnapshot(
    serverNow: _server.now,
    round: board._current.snapshot(),
  );

  void _needs(_Round round, ChallengePhase phase) {
    if (round.phase != phase) _fail(BoardFailure.roundMoved);
  }

  @override
  Future<ChallengeSnapshot> fetchState(String boardId) =>
      _call('state', () => _snapshot(_board(boardId)));

  @override
  Future<List<ChallengeRound>> fetchHistory(String boardId) => _call(
    'history',
    () => [
      for (final round in _board(boardId)._rounds)
        if (round.startedAt != null &&
            (round.phase == ChallengePhase.reveal ||
                round.phase == ChallengePhase.done))
          round.snapshot(),
    ],
  );

  @override
  Future<ChallengeSnapshot> addCandidate(
    String roundId, {
    required String candidateId,
    PromptMood? mood,
    String? ownText,
  }) => _change('add', roundId, (board, round) {
    if (round.candidates.any((c) => c.id == candidateId)) return;
    _needs(round, ChallengePhase.picking);
    if (round.candidates.length >= kMaxChallengeCandidates) {
      _fail(BoardFailure.candidateLimit);
    }
    if (ownText != null) {
      if (!board.isPrivate) _fail(BoardFailure.invalidSettings);
      final length = ownText.trim().runes.length;
      if (length < 1 || length > kIdeaMaxLength) {
        _fail(BoardFailure.invalidIdea);
      }
      round.candidates.add(
        _Candidate(candidateId, userId, null, ownText.trim(), own: true),
      );
    } else {
      board._addCard(round, candidateId, userId, mood);
    }
    round.revision++;
  });

  @override
  Future<ChallengeSnapshot> vote(String roundId, String candidateId) =>
      _change('vote', roundId, (board, round) {
        _needs(round, ChallengePhase.picking);
        if (!round.candidates.any((c) => c.id == candidateId)) {
          _fail(BoardFailure.roundMoved);
        }
        round.votes[userId] = candidateId;
        round.revision++;
      });

  @override
  Future<ChallengeSnapshot> setReady(String roundId, {required bool ready}) =>
      _change('ready', roundId, (board, round) {
        if (round.phase == ChallengePhase.drawing && ready) return;
        _needs(round, ChallengePhase.picking);
        ready ? round.ready.add(userId) : round.ready.remove(userId);
        board._count();
        round.revision++;
      });

  @override
  Future<ChallengeSnapshot> setOptions(
    String roundId,
    ChallengeOptions options,
  ) => _change('options', roundId, admin: true, (board, round) {
    _needs(round, ChallengePhase.picking);
    if (round.options == options) return;
    round
      ..options = options
      ..ready.clear()
      ..revision += 1;
  });

  @override
  Future<ChallengeSnapshot> start(String roundId) =>
      _change('start', roundId, admin: true, (board, round) {
        if (round.phase == ChallengePhase.drawing) return;
        _needs(round, ChallengePhase.picking);
        if (board.members().length < kMinChallengeMembers) {
          _fail(BoardFailure.notEnoughMembers);
        }
        board._begin(round);
        round.revision++;
      });

  @override
  Future<ChallengeSnapshot> voteExtension(String roundId) =>
      _change('extend', roundId, (board, round) {
        if (round.extended && round.extensionVotes.contains(userId)) return;
        final endsAt = round.endsAt;
        if (round.phase != ChallengePhase.drawing ||
            round.options.mode != ChallengeMode.team ||
            round.extended ||
            !_server.now.isBefore(endsAt!) ||
            _server.now.isBefore(endsAt.subtract(kExtensionWindow))) {
          _fail(BoardFailure.extensionNotAvailable);
        }
        round.extensionVotes.add(userId);
        board._count();
        round.revision++;
      });

  @override
  Future<ChallengeSnapshot> reveal(String roundId) =>
      _change('reveal', roundId, (board, round) {
        if (round.phase == ChallengePhase.picking) {
          _fail(BoardFailure.roundMoved);
        }
        if (round.phase != ChallengePhase.drawing) return;
        if (_server.now.isBefore(round.endsAt!)) {
          _fail(BoardFailure.roundMoved);
        }
        round
          ..phase = ChallengePhase.reveal
          ..revision += 1;
      });

  @override
  Future<ChallengeSnapshot> giveBadge(
    String roundId, {
    required String drawingId,
    required ChallengeBadge badge,
  }) => _change('badge', roundId, (board, round) {
    if (round.options.mode != ChallengeMode.versus) {
      _fail(BoardFailure.roundMoved);
    }
    _needs(round, ChallengePhase.reveal);
    final drawing = round.drawings.where((d) => d.id == drawingId).firstOrNull;
    if (drawing == null) _fail(BoardFailure.roundMoved);
    if (drawing.authorId == userId) _fail(BoardFailure.invalidSettings);
    for (final other in round.drawings) {
      if (other.badges.any((b) => b.badge == badge && b.giverId == userId)) {
        if (other.id == drawingId) return;
        _fail(BoardFailure.badgeAlreadyGiven);
      }
    }
    drawing.badges.add(GivenBadge(badge, userId));
    round.revision++;
  });

  @override
  Future<ChallengeSnapshot> nextRound(
    String boardId, {
    required int afterNumber,
    required ChallengeOptions options,
  }) => _change('next', _board(boardId)._current.id, admin: true, (board, _) {
    final round = board._current;
    if (round.number == afterNumber + 1) return;
    if (round.phase != ChallengePhase.reveal &&
        round.phase != ChallengePhase.done) {
      _fail(BoardFailure.roundMoved);
    }
    if (round.number >= kMaxChallengeRounds) _fail(BoardFailure.roundLimit);
    round
      ..phase = ChallengePhase.done
      ..revision += 1;
    board._open(round.number + 1, options);
  });

  @override
  Future<List<RoundStroke>> fetchRoundStrokes(
    String roundId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) => _call('strokes', () {
    final (_, round) = _find(roundId);
    final public =
        round.options.mode == ChallengeMode.team ||
        round.phase == ChallengePhase.reveal ||
        round.phase == ChallengePhase.done;
    return [
      for (final s in round.strokes)
        if (s.stroke.seq! > afterSeq && (public || s.authorId == userId))
          (stroke: s.stroke, drawingId: s.drawingId),
    ].take(limit).toList();
  });

  @override
  Future<SavedStrokes> saveRoundStrokes(String roundId, List<Stroke> strokes) =>
      _call('save', () {
        final (board, round) = _find(roundId);
        if (board.closed) _fail(BoardFailure.boardClosed);
        if (round.startedAt == null) _fail(BoardFailure.roundMoved);
        if (_server.now.isAfter(round.endsAt!.add(kChallengeSaveGrace))) {
          _fail(BoardFailure.roundTimeOver);
        }
        return board._save(round, userId, strokes);
      });
}

/// A pen line with [points] points somewhere on the paper.
Stroke testStroke(String id, {Random? random, int points = 4}) {
  final from = random == null ? 100.0 : random.nextInt(900).toDouble();
  return Stroke(
    id: id,
    tool: StrokeTool.pen,
    color: const Color(0xFFF07C9B),
    width: 12,
    points: [
      for (var i = 0; i < points; i++) ...[from + i * 20, from + i * 15],
    ],
  );
}
