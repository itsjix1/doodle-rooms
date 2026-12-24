import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../boards/domain/board_failure.dart';
import '../data/draft_store.dart';
import '../data/strokes_repository.dart';
import '../domain/save_batches.dart';
import '../domain/stroke.dart';
import 'canvas_controller.dart';

enum CanvasLoadState { loading, ready, failed }

/// The drawing of one board for the signed-in user: loads the saved
/// strokes, saves new ones, and keeps unsaved ones as a draft on the
/// device.
///
/// - [load] fetches every stroke page by page, then puts back the draft
///   from the last visit (strokes that were saved in the meantime are
///   skipped).
/// - [save] sends the unsaved strokes in batches. Each confirmed batch
///   becomes committed right away, which changes nothing in the drawing; on
///   failure the rest stay unsaved and saving again is safe, since stroke ids
///   are made on the device and the server skips ids it already has.
/// - Unsaved strokes are written to the [DraftStore] shortly after every
///   change ([draftDelay]), and right away by [flushDraft].
/// - A [readOnly] session (a finished board) only shows the saved strokes:
///   no drawing and no draft.
class BoardCanvasSession extends ChangeNotifier {
  BoardCanvasSession({
    required this.boardId,
    required this.userId,
    required this._strokes,
    required this._drafts,
    this.draftId,
    CanvasController? canvas,
    this._readOnly = false,
    this.draftDelay = const Duration(milliseconds: 700),
  }) : canvas = canvas ?? CanvasController() {
    this.canvas
      ..drawingEnabled = false
      ..addListener(_onCanvasChanged);
    _seenUnsavedRevision = this.canvas.document.unsavedRevision;
  }

  final String boardId;
  final String userId;
  final StrokesRepository _strokes;
  final DraftStore _drafts;
  final Duration draftDelay;

  /// What the draft is kept under; the board unless given (a board with
  /// rounds has a canvas for each).
  final String? draftId;

  /// Owned by the session: disposed with it.
  final CanvasController canvas;

  CanvasLoadState _loadState = CanvasLoadState.loading;
  CanvasLoadState get loadState => _loadState;

  bool _readOnly;

  /// True for a finished board: the drawing can be looked at only.
  bool get readOnly => _readOnly;

  bool _locked = false;

  /// While true nothing more can be drawn, but what was drawn can still be
  /// saved (the time of a round is over). A stroke still under the finger is
  /// ended and kept.
  bool get locked => _locked;
  set locked(bool value) {
    if (value == _locked) return;
    _locked = value;
    if (value) {
      canvas.eyedropper.cancel();
      canvas.strokeEnd();
    }
    canvas.drawingEnabled = _canDraw;
    notifyListeners();
  }

  bool get _canDraw =>
      !_readOnly && !_locked && _loadState == CanvasLoadState.ready;

  BoardFailure? _loadFailure;
  BoardFailure? get loadFailure => _loadFailure;

  bool _saving = false;
  bool get isSaving => _saving;

  bool _showDraftBanner = false;

  /// True after strokes from an earlier visit were restored, until they
  /// are saved, discarded or the banner is dismissed.
  bool get showDraftBanner => _showDraftBanner;

  int get unsavedCount => canvas.document.unsavedCount;
  bool get hasUnsaved => canvas.document.hasUnsaved;

  late int _seenUnsavedRevision;
  Timer? _draftTimer;
  bool _draftDirty = false;
  bool _disposed = false;

  String get _draftKey => draftKey(userId: userId, boardId: draftId ?? boardId);

  Future<void> load() async {
    _loadState = CanvasLoadState.loading;
    _loadFailure = null;
    canvas.drawingEnabled = false;
    notifyListeners();
    try {
      final strokes = await fetchAllStrokes(_strokes, boardId);
      var draft = const <Stroke>[];
      if (_readOnly) {
        // Nothing can be saved on a finished board any more.
        unawaited(_clearDraftQuietly());
      } else {
        try {
          draft = await _drafts.load(_draftKey);
        } on Object {
          // An unreadable draft must not keep the board from opening.
        }
      }
      if (_disposed) return;

      final document = canvas.document..loadCommitted(strokes);
      final restored = document.restoreUnsaved(draft);
      _seenUnsavedRevision = document.unsavedRevision;
      _showDraftBanner = restored > 0;
      _loadState = CanvasLoadState.ready;
      canvas.drawingEnabled = _canDraw;
      // Some draft strokes were saved already: rewrite the draft without
      // them.
      if (restored != draft.length) _scheduleDraftWrite();
      canvas.documentChanged();
    } on BoardFailureException catch (error) {
      if (_disposed) return;
      _loadFailure = error.failure;
      _loadState = CanvasLoadState.failed;
      notifyListeners();
    }
  }

  Future<BoardFailure?>? _running;

  /// Saves every unsaved stroke. Returns null when everything was saved
  /// (or there was nothing to save), or why saving stopped; strokes that
  /// were not saved stay unsaved. Called while a save is running, it waits
  /// for it and then saves whatever was drawn meanwhile.
  ///
  /// With [keepLast], the last strokes stay unsaved, so they can still be
  /// undone.
  Future<BoardFailure?> save({int keepLast = 0}) async {
    while (_running != null) {
      final failure = await _running;
      if (failure != null) return failure;
    }
    if (_disposed ||
        _readOnly ||
        _loadState != CanvasLoadState.ready ||
        canvas.document.unsavedCount <= keepLast) {
      return null;
    }
    final run = _saveUnsaved(keepLast);
    _running = run;
    try {
      return await run;
    } finally {
      _running = null;
    }
  }

  Future<BoardFailure?> _saveUnsaved(int keepLast) async {
    _saving = true;
    final unsaved = canvas.document.unsaved;
    var left = unsaved.length - keepLast;
    if (keepLast == 0) {
      canvas.historyLocked = true;
    } else {
      canvas.undoFloor = left;
    }
    notifyListeners();
    try {
      for (final batch in buildSaveBatches(unsaved.sublist(0, left))) {
        final (:seqs, :paintOrders) = await _strokes.saveStrokes(
          boardId,
          batch,
        );
        canvas.document.markSaved(seqs, paintOrders: paintOrders);
        left -= batch.length;
        if (!_disposed) {
          if (keepLast > 0) canvas.undoFloor = left;
          canvas.documentChanged();
        }
      }
      return null;
    } on BoardFailureException catch (error) {
      return error.failure;
    } finally {
      _saving = false;
      if (_disposed) {
        // The room closed mid-save: keep what is still unsaved.
        unawaited(_writeDraft());
      } else {
        canvas
          ..historyLocked = false
          ..undoFloor = 0;
        notifyListeners();
        unawaited(flushDraft());
      }
    }
  }

  /// Writes the draft now instead of after [draftDelay] (before leaving
  /// the room or when the app goes to the background).
  Future<void> flushDraft() async {
    _draftTimer?.cancel();
    _draftTimer = null;
    if (!_draftDirty) return;
    _draftDirty = false;
    await _writeDraft();
  }

  /// Throws the unsaved strokes away, here and in the draft.
  Future<void> discardUnsaved() async {
    canvas.document.discardUnsaved();
    canvas.documentChanged();
    await flushDraft();
  }

  /// The board finished while it was open: drawing stops, and unsaved
  /// strokes (which can no longer be saved) and the draft are dropped.
  void finish() {
    if (_readOnly) return;
    _readOnly = true;
    _showDraftBanner = false;
    canvas
      ..cancelActiveStroke()
      ..drawingEnabled = false;
    _draftTimer?.cancel();
    _draftDirty = false;
    canvas.document.discardUnsaved();
    _seenUnsavedRevision = canvas.document.unsavedRevision;
    canvas.documentChanged();
    unawaited(_clearDraftQuietly());
  }

  Future<void> _clearDraftQuietly() async {
    try {
      await _drafts.clear(_draftKey);
    } on Object {
      // Nothing to do about it.
    }
  }

  void dismissDraftBanner() {
    if (!_showDraftBanner) return;
    _showDraftBanner = false;
    notifyListeners();
  }

  void _onCanvasChanged() {
    final revision = canvas.document.unsavedRevision;
    if (revision != _seenUnsavedRevision) {
      _seenUnsavedRevision = revision;
      if (!canvas.document.hasUnsaved) _showDraftBanner = false;
      _scheduleDraftWrite();
    }
    notifyListeners();
  }

  void _scheduleDraftWrite() {
    if (_loadState != CanvasLoadState.ready || _readOnly) return;
    _draftDirty = true;
    _draftTimer?.cancel();
    _draftTimer = Timer(draftDelay, () => unawaited(flushDraft()));
  }

  Future<void> _writeDraft() async {
    try {
      await _drafts.save(_draftKey, canvas.document.unsaved);
    } on Object {
      // Out of space or similar: the strokes are still on screen and can be
      // saved; nothing useful to tell the user here.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _draftTimer?.cancel();
    if (_draftDirty) unawaited(_writeDraft());
    canvas
      ..removeListener(_onCanvasChanged)
      ..dispose();
    super.dispose();
  }
}
