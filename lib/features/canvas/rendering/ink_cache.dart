import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../application/canvas_controller.dart' show ActiveStroke;
import '../domain/canvas_space.dart';
import '../domain/drawing_document.dart';
import '../domain/stroke.dart';
import 'brush_stamps.dart';
import 'ink_frame.dart';
import 'live_ink.dart';
import 'stroke_painting.dart';

/// Cached images of the finished strokes (the ink layer), so a frame only
/// draws an image or two plus the strokes in progress, however many strokes
/// the board has.
///
/// - The **base** view has the whole canvas at the size it has on screen at
///   zoom 1. When zoomed in, a **detail** view has just the visible part at
///   full resolution, made once the gesture is over, so strokes stay sharp at
///   5x. While fingers move, the existing images are scaled.
/// - Strokes are added to the images they are missing in. Saving strokes
///   changes nothing: they stay in their place among the others.
/// - A stroke that comes a little late belongs under newer ones. Images from
///   before the latest strokes are kept, to go on from there: only what is above
///   it is painted again.
/// - A frame paints as much as its [InkBudget] allows. A drawing that takes
///   longer goes on in the next frames ([isBusy]); listeners are told to
///   paint again. Until a view is done it shows what it had before. Strokes
///   that were just finished are painted over it, so that none is ever gone
///   between the finger and the image.
///
/// Images are transparent where there is no ink, and the eraser clears to
/// transparent, so the paper shows through.
class InkCache extends ChangeNotifier {
  InkCache({this._newBudget = InkBudget.new}) {
    BrushStamps.ready.addListener(_onStampsReady);
  }

  final InkBudget Function() _newBudget;

  final _InkView _base = _InkView(showsProgress: true);
  final _InkView _detail = _InkView(showsProgress: false);

  /// All strokes in painting order, and what they were taken from.
  List<Stroke> _strokes = const [];
  (DrawingDocument, int)? _source;

  /// Outlines of strokes, to paint them again for another view.
  final Map<String, StrokeInk> _inks = {};

  /// Pending strokes that came one by one: they have to show at once.
  final Map<String, Stroke> _fresh = {};
  Set<String> _pendingIds = const {};

  /// Strokes in progress, by id.
  final Map<String, (Object, LiveInk)> _live = {};

  bool _disposed = false;
  bool _scheduled = false;

  /// Whether some of the ink is still to be painted.
  bool get isBusy => _base.isBusy || _detail.isBusy;

  /// How many strokes were painted into images; for tests.
  @visibleForTesting
  int get paintedStrokes => _base.paintedStrokes + _detail.paintedStrokes;

  void _onStampsReady() {
    // Whatever was painted without them.
    if (!_strokes.any(needsStamps) && _live.isEmpty) return;
    _inks.clear();
    _base.restart();
    _detail.restart();
    _clearLive();
    notifyListeners();
  }

  /// Brings the images up to date with [document] for [viewport]. Set
  /// [allowDetail] to false while the view is moving.
  void sync(
    DrawingDocument document,
    CanvasViewport viewport,
    double devicePixelRatio, {
    required bool allowDetail,
  }) {
    _syncStrokes(document);
    final budget = _newBudget();

    _base.sync(
      InkFrame.whole(viewport, devicePixelRatio),
      _strokes,
      fresh: _fresh,
      budget: budget,
      inkOf: _inkOf,
    );
    if (viewport.zoom <= 1.05) {
      _detail.clear();
    } else if (allowDetail) {
      _detail.sync(
        InkFrame.visible(viewport, devicePixelRatio),
        _strokes,
        fresh: _fresh,
        budget: budget,
        inkOf: _inkOf,
      );
    }
    if (!isBusy) {
      if (allowDetail || !_detail.hasImage) _fresh.clear();
    } else if (allowDetail || _base.isBusy) {
      _continue();
    }
  }

  void _syncStrokes(DrawingDocument document) {
    final source = (document, document.paintRevision);
    if (source == _source) return;
    _source = source;
    final pending = document.pending;
    _strokes = document.strokes;

    // More at once are a restored draft or strokes someone sent again: those
    // need not hurry.
    final added = [
      for (final stroke in pending)
        if (!_pendingIds.contains(stroke.id)) stroke,
    ];
    if (added.length <= 3) {
      for (final stroke in added) {
        _fresh[stroke.id] = stroke;
      }
    }
    _pendingIds = {for (final stroke in pending) stroke.id};

    if (_fresh.isNotEmpty || _inks.length > _strokes.length) {
      final ids = {for (final stroke in _strokes) stroke.id};
      _fresh.removeWhere((id, _) => !ids.contains(id));
      _inks.removeWhere((id, _) => !ids.contains(id));
    }
    if (_strokes.any(needsStamps)) BrushStamps.load();
  }

  StrokeInk _inkOf(Stroke stroke) {
    final kept = _inks[stroke.id];
    if (kept != null) return kept;
    final ink = StrokeInk(stroke);
    if (ink.isKept) _inks[stroke.id] = ink;
    return ink;
  }

  /// Asks for another frame after this one.
  void _continue() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  /// Draws the ink (inside a layer the caller opened) for [viewport].
  void paint(ui.Canvas canvas, CanvasViewport viewport) {
    _base.paint(canvas, viewport, _strokes, _fresh.values);
    if (_detail.hasImage) {
      final target = viewport.toScreenRect(_detail.shownRegion);
      canvas
        ..save()
        ..clipRect(target, doAntiAlias: false)
        // Replace the blurrier base pixels under the detail image.
        ..drawRect(target, ui.Paint()..blendMode = ui.BlendMode.clear);
      _detail.paint(canvas, viewport, _strokes, _fresh.values);
      canvas.restore();
    }
  }

  /// Draws [strokes], which are still in progress, over the ink. The canvas is
  /// that of [paint]. Set [isMoving] while the view is moving.
  void paintLive(
    ui.Canvas canvas,
    List<ActiveStroke> strokes,
    CanvasViewport viewport,
    double devicePixelRatio, {
    required bool isMoving,
  }) {
    if (_live.isNotEmpty) {
      final ids = {for (final stroke in strokes) stroke.id};
      _live.removeWhere((id, live) {
        if (ids.contains(id)) return false;
        live.$2.dispose();
        return true;
      });
    }
    if (strokes.isEmpty) return;
    // While the view moves, what comes into it must be there already.
    final frame = isMoving || viewport.zoom <= 1.05
        ? InkFrame.whole(viewport, devicePixelRatio)
        : InkFrame.visible(viewport, devicePixelRatio);
    canvas
      ..save()
      ..translate(viewport.canvasRect.left, viewport.canvasRect.top)
      ..scale(viewport.scale);
    for (final stroke in strokes) {
      final look = (
        stroke.tool,
        stroke.brush,
        stroke.shape,
        stroke.width,
        stroke.color,
      );
      var live = _live[stroke.id];
      if (live == null || live.$1 != look) {
        live?.$2.dispose();
        live = (look, LiveInk(stroke, viewport.canvasSize));
        _live[stroke.id] = live;
      }
      live.$2.paint(canvas, stroke, frame);
    }
    canvas.restore();
  }

  void _clearLive() {
    for (final (_, ink) in _live.values) {
      ink.dispose();
    }
    _live.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    BrushStamps.ready.removeListener(_onStampsReady);
    _base.clear();
    _detail.clear();
    _clearLive();
    _inks.clear();
    super.dispose();
  }
}

/// An image of the first [count] strokes.
class _Snapshot {
  _Snapshot(this.image, this.count, this.work);

  final ui.Image image;
  final int count;

  /// What it took to paint, in filled pixels.
  final double work;
}

/// The ink in one [InkFrame].
class _InkView {
  _InkView({required this.showsProgress});

  /// Whether a drawing may appear bit by bit when there is nothing to show
  /// instead.
  final bool showsProgress;

  /// Most snapshots kept, the newest included.
  static const int _maxSnapshots = 4;

  InkFrame? _frame;

  /// Strokes of the newest snapshot, by id.
  final List<String> _ids = [];

  /// From few strokes to many. The older ones are there to go on from when a
  /// stroke is taken back.
  final List<_Snapshot> _snapshots = [];

  /// The newest snapshot and a part of the next stroke.
  ui.Image? _partial;
  InkCursor? _cursor;

  /// The strokes in [_partial] that are not in the snapshot.
  List<String> _partialIds = const [];
  double _partialWork = 0;

  /// The last image that had all strokes; null when there were none.
  ({ui.Image image, InkFrame frame, List<Stroke> strokes})? _shown;
  Set<String>? _shownIds;

  bool isBusy = false;
  int paintedStrokes = 0;

  bool get hasImage => _shown != null;
  ui.Rect get shownRegion => _shown!.frame.region;

  void sync(
    InkFrame frame,
    List<Stroke> strokes, {
    required Map<String, Stroke> fresh,
    required InkBudget budget,
    required StrokeInk Function(Stroke) inkOf,
  }) {
    if (frame.isEmpty) {
      clear();
      return;
    }
    if (frame != _frame) {
      _frame = frame;
      _forgetWork();
    }
    if (!isBusy && identical(_shown?.strokes, strokes)) return;

    _keepCommon(strokes);
    final left = strokes.skip(_ids.length);
    final work = left.every((stroke) => fresh.containsKey(stroke.id))
        ? InkBudget.unlimited()
        : budget;
    if (_ids.length < strokes.length) {
      _add(frame, strokes, work, inkOf);
    }
    isBusy = _ids.length < strokes.length;
    if (!isBusy) {
      if (_snapshots.isEmpty) {
        _snapshots.add(_Snapshot(frame.image(null, (_) {}), 0, 0));
      }
      _shown?.image.dispose();
      _shown = strokes.isEmpty
          ? null
          : (
              image: _snapshots.last.image.clone(),
              frame: frame,
              strokes: strokes,
            );
      _shownIds = null;
    }
  }

  /// Goes back to what the images have in common with [strokes].
  void _keepCommon(List<Stroke> strokes) {
    var same = 0;
    final most = math.min(_ids.length, strokes.length);
    while (same < most && _ids[same] == strokes[same].id) {
      same++;
    }
    final partial = _partialIds;
    if (same < _ids.length ||
        same + partial.length > strokes.length ||
        partial.indexed.any((it) => it.$2 != strokes[same + it.$1].id)) {
      _forgetPartial();
    }
    while (_snapshots.isNotEmpty && _snapshots.last.count > same) {
      _snapshots.removeLast().image.dispose();
    }
    _ids.length = _snapshots.isEmpty ? 0 : _snapshots.last.count;
  }

  void _add(
    InkFrame frame,
    List<Stroke> strokes,
    InkBudget budget,
    StrokeInk Function(Stroke) inkOf,
  ) {
    final cursor = _cursor ??= InkCursor(_ids.length);
    final before = budget.pixels;
    final below = _partial ?? _snapshots.lastOrNull?.image;
    var finished = 0;
    var pixels = 0.0;
    final image = frame.image(below, (canvas) {
      if (budget.pixels.isInfinite) {
        // What it would cost, so that it is known what a snapshot saves.
        pixels = estimateInk(strokes.skip(cursor.stroke), frame.scale);
      }
      finished = paintStrokes(
        canvas,
        strokes,
        cursor,
        scale: frame.scale,
        budget: budget,
        region: frame.region,
        inkOf: inkOf,
      );
    });
    if (before.isFinite) pixels = before - budget.pixels;
    paintedStrokes += finished;
    _partial?.dispose();
    _partial = null;
    _partialWork += pixels;
    if (cursor.part > 0) {
      // Strokes finished on the way are in no snapshot of their own.
      _partial = image;
      _partialIds = [
        for (final stroke in strokes.getRange(_ids.length, cursor.stroke + 1))
          stroke.id,
      ];
      return;
    }
    _ids.addAll([
      for (final stroke in strokes.getRange(_ids.length, cursor.stroke))
        stroke.id,
    ]);
    _snapshots.add(
      _Snapshot(
        image,
        cursor.stroke,
        (_snapshots.lastOrNull?.work ?? 0) + _partialWork,
      ),
    );
    _partialWork = 0;
    _partialIds = const [];
    _cursor = null;
    _thinOut();
  }

  /// Drops the snapshots that save the least: the further back, the fewer.
  void _thinOut() {
    final last = _snapshots.last.work;
    double before(int i) => i == 0 ? 0 : _snapshots[i - 1].work;
    void drop(int i) => _snapshots.removeAt(i).image.dispose();

    // Not worth an image when the strokes after the one before it are painted
    // in part of a frame.
    for (var i = _snapshots.length - 2; i >= 0; i--) {
      if (last - before(i) < InkBudget.framePixels / 4) drop(i);
    }
    while (_snapshots.length > _maxSnapshots) {
      var least = 0;
      var saved = double.infinity;
      for (var i = 0; i < _snapshots.length - 1; i++) {
        final share =
            (_snapshots[i + 1].work - before(i)) /
            (last - _snapshots[i].work + 1);
        if (share < saved) {
          saved = share;
          least = i;
        }
      }
      drop(least);
    }
  }

  /// Draws what there is, and those of [fresh] it does not have. [strokes]
  /// are all there should be.
  void paint(
    ui.Canvas canvas,
    CanvasViewport viewport,
    List<Stroke> strokes,
    Iterable<Stroke> fresh,
  ) {
    final shown = _shown;
    if (shown != null) {
      shown.frame.draw(
        canvas,
        shown.image,
        viewport.toScreenRect(shown.frame.region),
      );
    } else if (showsProgress && _snapshots.isNotEmpty) {
      final frame = _frame!;
      frame.draw(
        canvas,
        _snapshots.last.image,
        viewport.toScreenRect(frame.region),
      );
    }
    if (fresh.isEmpty || identical(shown?.strokes, strokes)) return;
    final has = shown == null
        ? _ids.toSet()
        : _shownIds ??= {for (final stroke in shown.strokes) stroke.id};
    canvas
      ..save()
      ..translate(viewport.canvasRect.left, viewport.canvasRect.top)
      ..scale(viewport.scale);
    for (final stroke in fresh) {
      if (!has.contains(stroke.id)) paintStroke(canvas, stroke);
    }
    canvas.restore();
  }

  void _forgetPartial() {
    _partial?.dispose();
    _partial = null;
    _partialWork = 0;
    _partialIds = const [];
    _cursor = null;
  }

  void _forgetWork() {
    _forgetPartial();
    for (final snapshot in _snapshots) {
      snapshot.image.dispose();
    }
    _snapshots.clear();
    _ids.clear();
    isBusy = true;
  }

  /// Paints everything again, showing what there was until then.
  void restart() {
    if (_frame != null) _forgetWork();
  }

  void clear() {
    _forgetWork();
    _shown?.image.dispose();
    _shown = null;
    _shownIds = null;
    _frame = null;
    isBusy = false;
  }
}
