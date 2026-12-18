import 'stroke.dart';

/// The strokes of one board on this device.
///
/// - [committed]: saved on the server, in seq order. Immutable: they can
///   only be added, never undone or changed.
/// - [unsaved]: drawn here and not saved yet, in drawing order. They are
///   painted after the committed strokes and are what undo works on.
/// - a redo stack of unsaved strokes taken back with [undo]; drawing a new
///   stroke clears it.
///
/// Plain Dart with no listeners; the canvas controller wraps it.
class DrawingDocument {
  final List<Stroke> _committed = [];
  final Set<String> _committedIds = {};
  final List<Stroke> _unsaved = [];
  final List<Stroke> _redo = [];

  int _committedEpoch = 0;
  int _unsavedRevision = 0;

  List<Stroke> get committed => List.unmodifiable(_committed);
  List<Stroke> get unsaved => List.unmodifiable(_unsaved);

  int get committedCount => _committed.length;
  int get unsavedCount => _unsaved.length;
  bool get hasUnsaved => _unsaved.isNotEmpty;

  bool get canUndo => _unsaved.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Changes whenever committed strokes change other than by being added
  /// at the end. While it stays the same, [committed] only grows, so a
  /// painter can draw just the new strokes over what it already has.
  int get committedEpoch => _committedEpoch;

  /// Changes whenever [unsaved] changes.
  int get unsavedRevision => _unsavedRevision;

  bool isCommitted(String id) => _committedIds.contains(id);

  /// Replaces the committed strokes (each must have a seq), for example
  /// after loading the board. Unsaved strokes that are now committed are
  /// dropped from the unsaved list.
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
    _dropCommittedFromUnsaved();
  }

  /// Adds a stroke drawn on this device and clears the redo stack.
  void add(Stroke stroke) {
    assert(!stroke.isSaved);
    _unsaved.add(stroke);
    _redo.clear();
    _unsavedRevision++;
  }

  /// Takes back the last unsaved stroke. Saved strokes cannot be undone.
  Stroke? undo() {
    if (_unsaved.isEmpty) return null;
    final stroke = _unsaved.removeLast();
    _redo.add(stroke);
    _unsavedRevision++;
    return stroke;
  }

  Stroke? redo() {
    if (_redo.isEmpty) return null;
    final stroke = _redo.removeLast();
    _unsaved.add(stroke);
    _unsavedRevision++;
    return stroke;
  }

  /// Moves the unsaved strokes the server confirmed ([seqById]: stroke id
  /// to seq) to the committed strokes, same id, ordered by seq. Ids that
  /// are not unsaved here are ignored.
  void markSaved(Map<String, int> seqById) {
    if (seqById.isEmpty) return;
    final saved = <Stroke>[];
    _unsaved.removeWhere((stroke) {
      final seq = seqById[stroke.id];
      if (seq == null || _committedIds.contains(stroke.id)) return false;
      saved.add(stroke.withSeq(seq));
      return true;
    });
    // A stroke undone while it was being saved is saved anyway: it cannot
    // stay on the redo stack.
    _redo.removeWhere((stroke) {
      final seq = seqById[stroke.id];
      if (seq == null || _committedIds.contains(stroke.id)) return false;
      saved.add(stroke.withSeq(seq));
      return true;
    });
    if (saved.isEmpty) return;
    saved.sort((a, b) => a.seq!.compareTo(b.seq!));

    final appendOnly =
        _committed.isEmpty || saved.first.seq! > _committed.last.seq!;
    _committed.addAll(saved);
    _committedIds.addAll(saved.map((s) => s.id));
    if (!appendOnly) {
      _committed.sort((a, b) => a.seq!.compareTo(b.seq!));
      _committedEpoch++;
    }
    _unsavedRevision++;
  }

  /// Puts strokes from a saved draft back as unsaved strokes, after any
  /// unsaved ones. Strokes that are already committed (the draft was
  /// written before a save finished) or already here are skipped. Returns
  /// how many were restored.
  int restoreUnsaved(Iterable<Stroke> strokes) {
    final present = {..._committedIds, ..._unsaved.map((s) => s.id)};
    var restored = 0;
    for (final stroke in strokes) {
      if (!present.add(stroke.id)) continue;
      _unsaved.add(stroke.isSaved ? _unsavedCopy(stroke) : stroke);
      restored++;
    }
    if (restored > 0) _unsavedRevision++;
    return restored;
  }

  /// Drops every unsaved stroke and the redo stack.
  void discardUnsaved() {
    if (_unsaved.isEmpty && _redo.isEmpty) return;
    _unsaved.clear();
    _redo.clear();
    _unsavedRevision++;
  }

  void _dropCommittedFromUnsaved() {
    final before = _unsaved.length + _redo.length;
    _unsaved.removeWhere((s) => _committedIds.contains(s.id));
    _redo.removeWhere((s) => _committedIds.contains(s.id));
    if (_unsaved.length + _redo.length != before) _unsavedRevision++;
  }

  static Stroke _unsavedCopy(Stroke s) => Stroke(
    id: s.id,
    tool: s.tool,
    color: s.color,
    width: s.width,
    points: s.points,
  );
}
