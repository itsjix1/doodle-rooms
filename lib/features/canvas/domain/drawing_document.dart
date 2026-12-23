import 'dart:math' as math;

import 'stroke.dart';

/// The strokes of one canvas on this device.
///
/// All finished strokes are in one list in painting order ([strokes]),
/// whoever drew them and whether or not they are saved:
///
/// - [committed]: saved on the server. Immutable: they can only be added,
///   never undone or changed.
/// - [unsaved]: drawn here and not saved yet, in drawing order. They are
///   what undo works on.
/// - [remote]: finished strokes other members drew and have not saved yet,
///   as they arrived over the live channel. Each belongs to its author.
///
/// Next to it is a redo stack of unsaved strokes taken back with [undo];
/// drawing a new stroke clears it. Unsaved and remote strokes together are the
/// [pending] ones. A stroke id is only ever in one place: adding one that is
/// already anywhere is ignored, and committing a stroke takes it out of the
/// others.
///
/// A stroke gets its [Stroke.paintOrder] when it is finished: one more than the
/// highest known here, which includes everything its author could see. It keeps
/// it through undo and redo, drafts, live messages and saving, so none of them
/// changes how the drawing looks. The server has the last word when it returns
/// another one for a saved stroke.
///
/// Plain Dart with no listeners; the canvas controller wraps it.
class DrawingDocument {
  /// Every finished stroke, sorted by [comparePaintOrder].
  final List<Stroke> _strokes = [];

  /// The strokes of [_strokes].
  final Map<String, Stroke> _byId = {};

  /// Those drawn here, as they are in [_strokes], in drawing order.
  final List<Stroke> _unsaved = [];
  final List<Stroke> _redo = [];

  /// Author of each [remote] stroke.
  final Map<String, String> _remoteAuthors = {};

  /// What strokes got here that came without a paint order (from an app up to
  /// 1.3.1), so that one that comes again goes where it was.
  final Map<String, int> _givenHere = {};

  /// How far above the highest saved stroke the paint order of an unsaved one
  /// can be to be believed. Half of what the server accepts: after someone sent
  /// the highest one possible, the others still have room to go on.
  static const int maxOrderAhead = 500000;

  /// The highest paint order there has been. It never goes down, so a stroke
  /// never gets that of one that was taken back.
  int _highestOrder = 0;
  int _highestSavedOrder = 0;

  int _committedCount = 0;
  int _lastSeq = 0;

  int _paintRevision = 0;
  int _unsavedRevision = 0;
  int _remoteRevision = 0;
  int _revision = 0;

  late final _Cached<List<Stroke>> _strokesView = _Cached(
    () => List.unmodifiable(_strokes),
  );
  late final _Cached<List<Stroke>> _committedView = _Cached(
    () => List.unmodifiable(_strokes.where((s) => s.isSaved)),
  );
  late final _Cached<List<Stroke>> _pendingView = _Cached(
    () => List.unmodifiable(
      pendingCount == 0 ? const <Stroke>[] : _strokes.where((s) => !s.isSaved),
    ),
  );

  /// Every finished stroke, in the order they are painted.
  List<Stroke> get strokes => _strokesView.of(_revision);

  /// The saved ones, in the order they are painted.
  List<Stroke> get committed => _committedView.of(_revision);

  /// Unsaved and remote strokes, in the order they are painted. There may be
  /// committed ones in between.
  List<Stroke> get pending => _pendingView.of(_revision);

  List<Stroke> get unsaved => List.unmodifiable(_unsaved);

  /// In the order they are painted.
  List<Stroke> get remote => [
    for (final s in pending)
      if (_remoteAuthors.containsKey(s.id)) s,
  ];

  int get committedCount => _committedCount;
  int get unsavedCount => _unsaved.length;
  int get remoteCount => _remoteAuthors.length;
  int get pendingCount => _unsaved.length + _remoteAuthors.length;
  bool get hasUnsaved => _unsaved.isNotEmpty;

  bool get canUndo => _unsaved.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Highest seq of the committed strokes, 0 when there are none.
  int get lastSeq => _lastSeq;

  /// Changes whenever the drawing looks different: strokes came, went or moved
  /// in the painting order. Not when some were saved.
  int get paintRevision => _paintRevision;

  /// Changes whenever [unsaved] changes.
  int get unsavedRevision => _unsavedRevision;

  /// Changes whenever [remote] changes.
  int get remoteRevision => _remoteRevision;

  bool isCommitted(String id) => _byId[id]?.isSaved ?? false;

  /// The finished stroke [id], or null when it is not here.
  Stroke? operator [](String id) => _byId[id];

  /// Whether a stroke with [id] is anywhere in this document (the redo
  /// stack included).
  bool contains(String id) =>
      _byId.containsKey(id) || _redo.any((s) => s.id == id);

  /// Author of the remote stroke [id], or null when it is not remote.
  String? remoteAuthorOf(String id) => _remoteAuthors[id];

  /// Replaces the committed strokes (each must have a seq), for example
  /// after loading the board. Pending strokes that are now committed are
  /// dropped from their lists.
  void loadCommitted(Iterable<Stroke> strokes) {
    if (_committedCount > 0) {
      _strokes.removeWhere((s) => s.isSaved);
      _byId.removeWhere((_, s) => s.isSaved);
      _committedCount = 0;
      _highestSavedOrder = 0;
      _lastSeq = 0;
    }
    _painted();
    addCommitted(strokes);
  }

  /// Adds saved strokes fetched from the server (each must have a seq).
  /// Pending copies of them are dropped. Returns how many were added; of the
  /// strokes that were committed already, that counts those that turned out to
  /// have another place in the painting order.
  int addCommitted(Iterable<Stroke> strokes) {
    final added = <Stroke>[];
    final seen = <String>{};
    final dropped = <String>{};
    var count = 0;
    for (final fetched in strokes) {
      assert(fetched.isSaved);
      if (!seen.add(fetched.id)) continue;
      final stroke = fetched.paintOrder == null
          ? fetched.withPaintOrder(fetched.seq!)
          : fetched;
      final here = _byId[stroke.id];
      if (here == null) {
        added.add(stroke);
        _byId[stroke.id] = stroke;
        dropped.add(stroke.id);
      } else if (!here.isSaved) {
        _replace(here, stroke);
        dropped.add(stroke.id);
      } else if (here.paintOrder != stroke.paintOrder) {
        _replace(here, stroke);
      } else {
        continue;
      }
      count++;
    }
    _insertAll(added);
    if (dropped.isNotEmpty) _dropPending(dropped);
    return count;
  }

  /// Adds a stroke drawn on this device and clears the redo stack. Returns it
  /// with its paint order.
  Stroke add(Stroke stroke) => addLine([stroke]).single;

  /// Adds the [pieces] of one line drawn on this device, with one paint order
  /// for all, and clears the redo stack. Returns them with it.
  List<Stroke> addLine(List<Stroke> pieces) {
    final order = _highestOrder + 1;
    final line = [
      for (final piece in pieces)
        () {
          assert(!piece.isSaved);
          return piece.withPaintOrder(order);
        }(),
    ];
    for (final piece in line) {
      _byId[piece.id] = piece;
    }
    _insertAll(line);
    _unsaved.addAll(line);
    _redo.clear();
    _unsavedRevision++;
    return line;
  }

  /// Takes back the last unsaved stroke. Saved strokes cannot be undone.
  Stroke? undo() {
    if (_unsaved.isEmpty) return null;
    final stroke = _unsaved.removeLast();
    _removeAll([stroke]);
    _redo.add(stroke);
    _unsavedRevision++;
    return stroke;
  }

  /// Draws the stroke that was taken back last again, where it was: under
  /// whatever others drew over it meanwhile.
  Stroke? redo() {
    if (_redo.isEmpty) return null;
    final stroke = _redo.removeLast();
    _byId[stroke.id] = stroke;
    _insertAll([stroke]);
    _unsaved.add(stroke);
    _unsavedRevision++;
    return stroke;
  }

  /// Adds a finished stroke another member drew and has not saved. One without
  /// a paint order, or with one that makes no sense, goes on top. When the
  /// stroke is here already, only its paint order can still change. Returns
  /// whether the drawing changed.
  bool addRemote(Stroke stroke, {required String authorId}) {
    final id = stroke.id;
    final here = _byId[id];
    if (here != null) {
      final order = _believable(stroke.paintOrder);
      if (_remoteAuthors[id] != authorId ||
          order == null ||
          order == here.paintOrder) {
        return false;
      }
      _replace(here, here.withPaintOrder(order));
      _remoteRevision++;
      return true;
    }
    if (contains(id)) return false;
    final added = stroke.withoutSeq().withPaintOrder(
      _believable(stroke.paintOrder) ??
          _givenHere.putIfAbsent(id, () => _highestOrder + 1),
    );
    _remoteAuthors[id] = authorId;
    _byId[id] = added;
    _insertAll([added]);
    _remoteRevision++;
    return true;
  }

  int? _believable(int? order) =>
      order != null && order <= _highestSavedOrder + maxOrderAhead
      ? order
      : null;

  /// Removes the remote strokes in [ids] (only those of [authorId] when
  /// given). Returns how many were removed.
  int removeRemote(Iterable<String> ids, {String? authorId}) => _removeRemote([
    for (final id in ids.toSet())
      if (_remoteAuthors[id] case final author?
          when authorId == null || author == authorId)
        id,
  ]);

  /// Removes every remote stroke of [authorId] (they left the room).
  int removeRemoteOf(String authorId) => _removeRemote([
    for (final MapEntry(key: id, value: author) in _remoteAuthors.entries)
      if (author == authorId) id,
  ]);

  /// Drops every remote stroke.
  void clearRemote() => _removeRemote(_remoteAuthors.keys.toList());

  int _removeRemote(List<String> ids) {
    if (ids.isEmpty) return 0;
    _removeAll([for (final id in ids) _byId[id]!]);
    ids.forEach(_remoteAuthors.remove);
    _remoteRevision++;
    return ids.length;
  }

  /// The server confirmed the pending strokes in [seqById] (stroke id to
  /// seq): they are committed now, and stay where they are unless
  /// [paintOrders] has another place for them.
  ///
  /// Without [remoteAuthorId] (this device saved them): unsaved and remote
  /// strokes. With it (that member says they saved them): only that member's
  /// remote strokes, never this device's. Ids that are not pending here are
  /// ignored. Returns the ids that are committed now and were not before.
  Set<String> markSaved(
    Map<String, int> seqById, {
    Map<String, int> paintOrders = const {},
    String? remoteAuthorId,
  }) {
    final moved = <String>{};
    for (final MapEntry(key: id, value: seq) in seqById.entries) {
      if (remoteAuthorId != null && _remoteAuthors[id] != remoteAuthorId) {
        continue;
      }
      var order = paintOrders[id];
      if (remoteAuthorId != null) order = _believable(order);
      final here = _byId[id];
      if (here != null) {
        if (here.isSaved) continue;
        _replace(
          here,
          here.withSeq(seq).withPaintOrder(order ?? here.paintOrder!),
        );
      } else {
        // A stroke undone while it was being saved is saved anyway: it cannot
        // stay on the redo stack.
        final undone = _redo.where((s) => s.id == id).firstOrNull;
        if (undone == null) continue;
        final saved = undone
            .withSeq(seq)
            .withPaintOrder(order ?? undone.paintOrder!);
        _byId[id] = saved;
        _insertAll([saved]);
      }
      moved.add(id);
    }
    if (moved.isNotEmpty) _dropPending(moved);
    return moved;
  }

  /// Puts strokes from a saved draft back as unsaved strokes, after any
  /// unsaved ones. They are painted where they were; those of an older app,
  /// without a paint order, on top. Strokes that are already committed (the
  /// draft was written before a save finished) or already here are skipped.
  /// Returns how many were restored.
  int restoreUnsaved(Iterable<Stroke> strokes) {
    final restored = <Stroke>[];
    var next = _highestOrder;
    for (final stroke in strokes) {
      if (contains(stroke.id)) continue;
      final order = _believable(stroke.paintOrder) ?? next + 1;
      next = math.max(next, order);
      final copy = stroke.withoutSeq().withPaintOrder(order);
      _byId[copy.id] = copy;
      restored.add(copy);
    }
    if (restored.isEmpty) return 0;
    _insertAll(restored);
    _unsaved.addAll(restored);
    _unsavedRevision++;
    return restored.length;
  }

  /// Drops every unsaved stroke and the redo stack.
  void discardUnsaved() {
    if (_unsaved.isEmpty && _redo.isEmpty) return;
    _removeAll(_unsaved);
    _unsaved.clear();
    _redo.clear();
    _unsavedRevision++;
  }

  // --- The list ----------------------------------------------------------------

  void _painted() {
    _paintRevision++;
    _revision++;
  }

  /// Where [stroke] is in [_strokes], or belongs.
  int _placeOf(Stroke stroke) {
    var from = 0;
    var to = _strokes.length;
    // Nearly always at the end.
    if (to > 0 && comparePaintOrder(_strokes.last, stroke) < 0) return to;
    while (from < to) {
      final middle = (from + to) >> 1;
      if (comparePaintOrder(_strokes[middle], stroke) < 0) {
        from = middle + 1;
      } else {
        to = middle;
      }
    }
    return from;
  }

  /// Adds strokes that are in [_byId] already.
  void _insertAll(List<Stroke> strokes) {
    if (strokes.isEmpty) return;
    if (strokes.length > 16) {
      _strokes
        ..addAll(strokes)
        ..sort(comparePaintOrder);
    } else {
      for (final stroke in strokes) {
        _strokes.insert(_placeOf(stroke), stroke);
      }
    }
    strokes.forEach(_note);
    _painted();
  }

  /// Takes in what is known from [stroke].
  void _note(Stroke stroke) {
    final order = stroke.paintOrder!;
    _highestOrder = math.max(_highestOrder, order);
    if (!stroke.isSaved) return;
    _committedCount++;
    _highestSavedOrder = math.max(_highestSavedOrder, order);
    _lastSeq = math.max(_lastSeq, stroke.seq!);
  }

  /// Removes pending strokes.
  void _removeAll(List<Stroke> strokes) {
    if (strokes.isEmpty) return;
    if (strokes.length > 16) {
      final ids = {for (final stroke in strokes) stroke.id};
      _strokes.removeWhere((s) => ids.contains(s.id));
    } else {
      for (final stroke in strokes) {
        _strokes.removeAt(_placeOf(stroke));
      }
    }
    for (final stroke in strokes) {
      _byId.remove(stroke.id);
    }
    _painted();
  }

  /// Puts [next] in the place of [here], the same stroke, or where its paint
  /// order says.
  void _replace(Stroke here, Stroke next) {
    final place = _placeOf(here);
    if (here.paintOrder == next.paintOrder) {
      _strokes[place] = next;
      _revision++;
    } else {
      _strokes.removeAt(place);
      _strokes.insert(_placeOf(next), next);
      _painted();
    }
    _byId[next.id] = next;
    if (here.isSaved) _committedCount--;
    _note(next);
  }

  /// These strokes are committed now.
  void _dropPending(Set<String> ids) {
    final before = _unsaved.length + _redo.length;
    _unsaved.removeWhere((s) => ids.contains(s.id));
    _redo.removeWhere((s) => ids.contains(s.id));
    if (_unsaved.length + _redo.length != before) _unsavedRevision++;
    final remoteBefore = _remoteAuthors.length;
    ids.forEach(_remoteAuthors.remove);
    if (_remoteAuthors.length != remoteBefore) _remoteRevision++;
  }
}

/// Something worked out from the document, until its revision changes.
class _Cached<T extends Object> {
  _Cached(this._make);

  final T Function() _make;
  T? _value;
  int _revision = -1;

  T of(int revision) {
    final value = _value;
    if (value != null && _revision == revision) return value;
    _revision = revision;
    return _value = _make();
  }
}
