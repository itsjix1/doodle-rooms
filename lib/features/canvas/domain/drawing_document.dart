import 'stroke.dart';

/// The strokes of one board on this device.
///
/// - [committed]: saved on the server, in seq order. Immutable: they can
///   only be added, never undone or changed.
/// - [unsaved]: drawn here and not saved yet, in drawing order. They are
///   what undo works on.
/// - [remote]: finished strokes other members drew and have not saved yet,
///   as they arrived over the live channel. Each belongs to its author.
/// - a redo stack of unsaved strokes taken back with [undo]; drawing a new
///   stroke clears it.
///
/// Unsaved and remote strokes together are the [pending] strokes, painted
/// after the committed ones in the order they were added here (one that came
/// late, in the order of its author). A stroke id is in at most one of these
/// lists: adding one that is already anywhere is ignored, and committing a
/// stroke takes it out of the others.
///
/// Plain Dart with no listeners; the canvas controller wraps it.
class DrawingDocument {
  final List<Stroke> _committed = [];
  final Set<String> _committedIds = {};
  final List<Stroke> _unsaved = [];
  final List<Stroke> _redo = [];
  final List<Stroke> _remote = [];

  /// Author of each [remote] stroke.
  final Map<String, String> _remoteAuthors = {};

  /// Painting order of pending strokes: when they were added here.
  final Map<String, int> _order = {};
  int _nextOrder = 0;

  int _committedEpoch = 0;
  int _unsavedRevision = 0;
  int _remoteRevision = 0;

  List<Stroke>? _pendingCache;
  int _pendingCacheRevision = -1;

  List<Stroke> get committed => List.unmodifiable(_committed);
  List<Stroke> get unsaved => List.unmodifiable(_unsaved);
  List<Stroke> get remote => List.unmodifiable(_remote);

  int get committedCount => _committed.length;
  int get unsavedCount => _unsaved.length;
  int get remoteCount => _remote.length;
  int get pendingCount => _unsaved.length + _remote.length;
  bool get hasUnsaved => _unsaved.isNotEmpty;

  bool get canUndo => _unsaved.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Highest seq of the committed strokes, 0 when there are none.
  int get lastSeq => _committed.isEmpty ? 0 : _committed.last.seq!;

  /// Changes whenever committed strokes change other than by being added
  /// at the end. While it stays the same, [committed] only grows, so a
  /// painter can draw just the new strokes over what it already has.
  int get committedEpoch => _committedEpoch;

  /// Changes whenever [unsaved] changes.
  int get unsavedRevision => _unsavedRevision;

  /// Changes whenever [remote] changes.
  int get remoteRevision => _remoteRevision;

  /// Changes whenever [pending] changes.
  int get pendingRevision => _unsavedRevision + _remoteRevision;

  /// Unsaved and remote strokes in the order they were added here: the
  /// order they are painted in, over the committed strokes.
  List<Stroke> get pending {
    final revision = pendingRevision;
    final cached = _pendingCache;
    if (cached != null && _pendingCacheRevision == revision) return cached;
    final List<Stroke> merged;
    if (_remote.isEmpty) {
      merged = List.unmodifiable(_unsaved);
    } else if (_unsaved.isEmpty) {
      merged = List.unmodifiable(_remote);
    } else {
      merged = List.unmodifiable(
        [..._unsaved, ..._remote]
          ..sort((a, b) => _order[a.id]!.compareTo(_order[b.id]!)),
      );
    }
    _pendingCache = merged;
    _pendingCacheRevision = revision;
    return merged;
  }

  bool isCommitted(String id) => _committedIds.contains(id);

  /// Whether a stroke with [id] is anywhere in this document (the redo
  /// stack included).
  bool contains(String id) =>
      _committedIds.contains(id) ||
      _order.containsKey(id) ||
      _redo.any((s) => s.id == id);

  /// Author of the remote stroke [id], or null when it is not remote.
  String? remoteAuthorOf(String id) => _remoteAuthors[id];

  /// Remote strokes of [authorId], in arrival order.
  List<Stroke> remoteOf(String authorId) => [
    for (final s in _remote)
      if (_remoteAuthors[s.id] == authorId) s,
  ];

  /// Replaces the committed strokes (each must have a seq), for example
  /// after loading the board. Pending strokes that are now committed are
  /// dropped from their lists.
  void loadCommitted(Iterable<Stroke> strokes) {
    assert(strokes.every((s) => s.isSaved));
    _committed
      ..clear()
      ..addAll(strokes)
      ..sort((a, b) => a.seq!.compareTo(b.seq!));
    _committedIds
      ..clear()
      ..addAll(_committed.map((s) => s.id));
    _committedEpoch++;
    _dropCommittedFromPending();
  }

  /// Adds saved strokes fetched from the server (each must have a seq),
  /// keeping seq order. Strokes already committed are skipped; pending
  /// copies of the others are dropped. Returns how many were added.
  int addCommitted(Iterable<Stroke> strokes) {
    final added = <Stroke>[];
    for (final stroke in strokes) {
      assert(stroke.isSaved);
      if (_committedIds.contains(stroke.id)) continue;
      if (added.any((s) => s.id == stroke.id)) continue;
      added.add(stroke);
    }
    if (added.isEmpty) return 0;
    _insertCommitted(added);
    _dropCommittedFromPending();
    return added.length;
  }

  /// Adds a stroke drawn on this device and clears the redo stack.
  void add(Stroke stroke) {
    assert(!stroke.isSaved);
    _unsaved.add(stroke);
    _order[stroke.id] = _nextOrder++;
    _redo.clear();
    _unsavedRevision++;
  }

  /// Takes back the last unsaved stroke. Saved strokes cannot be undone.
  Stroke? undo() {
    if (_unsaved.isEmpty) return null;
    final stroke = _unsaved.removeLast();
    _order.remove(stroke.id);
    _redo.add(stroke);
    _unsavedRevision++;
    return stroke;
  }

  Stroke? redo() {
    if (_redo.isEmpty) return null;
    final stroke = _redo.removeLast();
    _unsaved.add(stroke);
    _order[stroke.id] = _nextOrder++;
    _unsavedRevision++;
    return stroke;
  }

  /// Adds a finished stroke another member drew and has not saved, painted
  /// over every pending stroke so far; or, when it comes late, right under
  /// the remote stroke [before]. Ignored (returns false) when a stroke with
  /// this id is already here.
  bool addRemote(Stroke stroke, {required String authorId, String? before}) {
    if (contains(stroke.id)) return false;
    final unsavedCopy = stroke.isSaved ? _unsavedCopy(stroke) : stroke;
    _remoteAuthors[stroke.id] = authorId;
    final at = before == null ? -1 : _remote.indexWhere((s) => s.id == before);
    if (at < 0) {
      _remote.add(unsavedCopy);
      _order[stroke.id] = _nextOrder++;
    } else {
      _remote.insert(at, unsavedCopy);
      final place = _order[before]!;
      _order.updateAll((_, order) => order >= place ? order + 1 : order);
      _order[stroke.id] = place;
      _nextOrder++;
    }
    _remoteRevision++;
    return true;
  }

  /// Removes the remote strokes in [ids] (only those of [authorId] when
  /// given). Returns how many were removed.
  int removeRemote(Iterable<String> ids, {String? authorId}) {
    final wanted = ids.toSet();
    return _removeRemoteWhere(
      (s) =>
          wanted.contains(s.id) &&
          (authorId == null || _remoteAuthors[s.id] == authorId),
    );
  }

  /// Removes every remote stroke of [authorId] (they left the room).
  int removeRemoteOf(String authorId) =>
      _removeRemoteWhere((s) => _remoteAuthors[s.id] == authorId);

  /// Moves the pending strokes the server confirmed ([seqById]: stroke id
  /// to seq) to the committed strokes, same id, ordered by seq. Without
  /// [remoteAuthorId] (this device saved them): unsaved and remote
  /// strokes. With it (that member says they saved them): only that
  /// member's remote strokes, never this device's. Ids that are not
  /// pending here are ignored. Returns the ids that were moved.
  Set<String> markSaved(Map<String, int> seqById, {String? remoteAuthorId}) {
    if (seqById.isEmpty) return const {};
    final saved = <Stroke>[];
    bool take(Stroke stroke) {
      final seq = seqById[stroke.id];
      if (seq == null || _committedIds.contains(stroke.id)) return false;
      if (saved.any((s) => s.id == stroke.id)) return true;
      saved.add(stroke.withSeq(seq));
      return true;
    }

    final unsavedBefore = _unsaved.length + _redo.length;
    if (remoteAuthorId == null) {
      _unsaved.removeWhere(take);
      // A stroke undone while it was being saved is saved anyway: it
      // cannot stay on the redo stack.
      _redo.removeWhere(take);
    }
    final remoteBefore = _remote.length;
    _remote.removeWhere(
      (s) =>
          (remoteAuthorId == null || _remoteAuthors[s.id] == remoteAuthorId) &&
          take(s),
    );
    if (saved.isEmpty) return const {};
    for (final stroke in saved) {
      _order.remove(stroke.id);
      _remoteAuthors.remove(stroke.id);
    }
    _insertCommitted(saved);
    if (_unsaved.length + _redo.length != unsavedBefore) _unsavedRevision++;
    if (_remote.length != remoteBefore) _remoteRevision++;
    return {for (final s in saved) s.id};
  }

  /// Puts strokes from a saved draft back as unsaved strokes, after any
  /// unsaved ones. Strokes that are already committed (the draft was
  /// written before a save finished) or already here are skipped. Returns
  /// how many were restored.
  int restoreUnsaved(Iterable<Stroke> strokes) {
    final present = {
      ..._committedIds,
      ..._order.keys,
      ..._redo.map((s) => s.id),
    };
    var restored = 0;
    for (final stroke in strokes) {
      if (!present.add(stroke.id)) continue;
      _unsaved.add(stroke.isSaved ? _unsavedCopy(stroke) : stroke);
      _order[stroke.id] = _nextOrder++;
      restored++;
    }
    if (restored > 0) _unsavedRevision++;
    return restored;
  }

  /// Drops every unsaved stroke and the redo stack.
  void discardUnsaved() {
    if (_unsaved.isEmpty && _redo.isEmpty) return;
    for (final s in _unsaved) {
      _order.remove(s.id);
    }
    _unsaved.clear();
    _redo.clear();
    _unsavedRevision++;
  }

  /// Drops every remote stroke.
  void clearRemote() => _removeRemoteWhere((_) => true);

  /// Adds saved strokes to [_committed] keeping seq order, and bumps the
  /// epoch unless they all go at the end.
  void _insertCommitted(List<Stroke> strokes) {
    strokes.sort((a, b) => a.seq!.compareTo(b.seq!));
    final appendOnly =
        _committed.isEmpty || strokes.first.seq! > _committed.last.seq!;
    _committed.addAll(strokes);
    _committedIds.addAll(strokes.map((s) => s.id));
    if (!appendOnly) {
      _committed.sort((a, b) => a.seq!.compareTo(b.seq!));
      _committedEpoch++;
    }
  }

  int _removeRemoteWhere(bool Function(Stroke) test) {
    final removed = <String>[];
    _remote.removeWhere((s) {
      if (!test(s)) return false;
      removed.add(s.id);
      return true;
    });
    if (removed.isEmpty) return 0;
    for (final id in removed) {
      _order.remove(id);
      _remoteAuthors.remove(id);
    }
    _remoteRevision++;
    return removed.length;
  }

  void _dropCommittedFromPending() {
    final before = _unsaved.length + _redo.length;
    _unsaved.removeWhere((s) => _committedIds.contains(s.id));
    _redo.removeWhere((s) => _committedIds.contains(s.id));
    if (_unsaved.length + _redo.length != before) _unsavedRevision++;
    _removeRemoteWhere((s) => _committedIds.contains(s.id));
    _order.removeWhere((id, _) => _committedIds.contains(id));
  }

  static Stroke _unsavedCopy(Stroke s) => Stroke(
    id: s.id,
    tool: s.tool,
    color: s.color,
    width: s.width,
    points: s.points,
    brush: s.brush,
  );
}
