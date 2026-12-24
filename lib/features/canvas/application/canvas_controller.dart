import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/canvas_gestures.dart';
import '../domain/canvas_shape.dart';
import '../domain/canvas_space.dart';
import '../domain/drawing_document.dart';
import '../domain/stroke.dart';
import '../domain/stroke_points.dart';
import 'eyedropper.dart';

/// Brush sizes a tool starts with, in logical units.
const Map<StrokeTool, double> kDefaultStrokeWidths = {
  StrokeTool.pen: 8,
  StrokeTool.marker: 28,
  StrokeTool.eraser: 36,
};

/// Colour the pen starts with (the brand ink).
const Color kDefaultInkColor = Color(0xFF1E1E24);

/// A stroke still being drawn, in logical units: the one under the finger
/// here, or one another member is drawing.
class ActiveStroke {
  const ActiveStroke({
    required this.id,
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
    this.brush,
    this.shape = false,
  });

  final String id;
  final StrokeTool tool;
  final Color color;
  final double width;
  final List<double> points;

  /// Id of the brush of a pen stroke; null for a plain line.
  final String? brush;

  /// See [Stroke.shape]. Only here: the others get a shape once it is finished,
  /// because all of its points can still change.
  final bool shape;
}

/// Told about the stroke being drawn on this device, to stream it to the
/// other members. Of a shape it only hears [localStrokeEnded], when one was
/// drawn.
abstract interface class LocalStrokeListener {
  /// A stroke started with its first point.
  void localStrokeStarted(ActiveStroke stroke);

  /// [stroke] got more points (its list keeps growing in place).
  void localStrokePointsAdded(ActiveStroke stroke);

  /// The finger lifted: [stroke] has its last point, and [pieces] are the
  /// strokes added to the document for it (the first one has the same id).
  /// Called before listeners are notified of the new strokes.
  void localStrokeEnded(ActiveStroke stroke, List<Stroke> pieces);

  /// The stroke was dropped (a second finger turned it into a pinch).
  void localStrokeCancelled(String id);
}

/// Repaint signal for the canvas only: the stroke under the finger and the
/// viewport change many times a second, and nothing but the painter needs
/// to know.
class _PaintSignal extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// State of the drawing engine: the [document], the current tool, colour
/// and sizes, the [viewport], and the stroke being drawn. Receives gestures
/// from a [CanvasGestureTracker].
///
/// Notifies its listeners when the document or the tool settings change
/// (not on every finger movement; that goes to [paintSignal]).
class CanvasController extends ChangeNotifier implements CanvasGestureTarget {
  CanvasController({
    DrawingDocument? document,
    String Function()? newId,
    this.canvasSize = CanvasSpace.size,
  }) : document = document ?? DrawingDocument(),
       _newId = newId ?? _uuid.v4;

  static const _uuid = Uuid();

  /// How much each new input point is pulled towards the previous one, to
  /// smooth finger jitter (0 = raw input). Applied while drawing, so the
  /// saved points are the smoothed ones.
  static const double streamline = 0.35;

  /// Input points closer than this (logical units) to the last one are
  /// skipped.
  static const double minPointDistance = 0.4;

  final DrawingDocument document;

  /// The canvas in logical units; that of a board by default.
  final Size canvasSize;
  final String Function() _newId;

  /// Streams the local stroke to the other members (the live session).
  LocalStrokeListener? strokeListener;

  final _PaintSignal _paintSignal = _PaintSignal();

  /// Fires on every change the painter needs (active stroke, viewport).
  Listenable get paintSignal => _paintSignal;

  StrokeTool _tool = StrokeTool.pen;

  /// The last one that was not the eraser.
  StrokeTool _inkTool = StrokeTool.pen;
  Color _color = kDefaultInkColor;
  final Map<StrokeTool, double> _widths = Map.of(kDefaultStrokeWidths);

  StrokeTool get tool => _tool;
  Color get color => _color;

  /// Id of the brush the pen draws with; null for a plain line. The other
  /// tools have none.
  String? get brush => _brush;
  String? _brush;

  /// What the pen and the marker draw; null for lines by hand. It stays as it
  /// is until another one is picked, also while the eraser is in use.
  CanvasShape? get shape => _shape;
  CanvasShape? _shape;

  /// Whether a finger draws a [shape] now. The eraser does not.
  bool get drawsShapes => _shape != null && _tool != StrokeTool.eraser;

  double get width => _widths[_tool]!;
  double widthOf(StrokeTool tool) => _widths[tool]!;

  /// While true (a save is running), undo and redo are off, so a stroke
  /// that is being sent cannot be taken back halfway.
  bool _historyLocked = false;
  bool get historyLocked => _historyLocked;
  set historyLocked(bool value) {
    if (value == _historyLocked) return;
    _historyLocked = value;
    notifyListeners();
  }

  /// How many of the oldest unsaved strokes are being saved: undo stops at
  /// them.
  int _undoFloor = 0;
  set undoFloor(int value) {
    if (value == _undoFloor) return;
    _undoFloor = value;
    notifyListeners();
  }

  bool get canUndo => !_historyLocked && document.unsavedCount > _undoFloor;
  bool get canRedo => !_historyLocked && document.canRedo;

  /// False while the board is loading or closed: gestures still pan and
  /// zoom but draw nothing, and there is no colour to pick.
  bool get drawingEnabled => _drawingEnabled;
  bool _drawingEnabled = true;
  set drawingEnabled(bool value) {
    _drawingEnabled = value;
    if (!value) eyedropper.cancel();
  }

  /// While it is active, the finger picks a colour instead of drawing. Nobody
  /// else hears of it. Picking another tool or colour ends it.
  late final Eyedropper eyedropper = Eyedropper(
    onPicked: (color) {
      // With the pen or the marker, whichever was in use last.
      _color = color.withAlpha(0xFF);
      _useTool(_inkTool);
    },
    onActiveChanged: notifyListeners,
  );

  void toggleEyedropper() {
    if (eyedropper.isActive) return eyedropper.cancel();
    if (!drawingEnabled) return;
    // Whatever another finger is drawing is done.
    strokeEnd();
    eyedropper.start();
  }

  late CanvasViewport _viewport = CanvasViewport(
    size: Size.zero,
    canvasSize: canvasSize,
  );
  CanvasViewport get viewport => _viewport;

  bool _transforming = false;
  bool get isTransforming => _transforming;
  CanvasViewport? _transformStart;
  Offset _transformFocal = Offset.zero;
  double _transformSpan = 0;

  List<double>? _active;
  String? _activeId;
  Offset? _lastRaw;

  /// Where the finger that draws a shape went down.
  Offset? _shapeFrom;

  ActiveStroke? get activeStroke {
    final points = _active;
    final id = _activeId;
    if (points == null || id == null) return null;
    final isShape = _shapeFrom != null;
    return ActiveStroke(
      id: id,
      tool: _tool,
      color: _color,
      // A shape has the saved width already, as it has the saved points.
      width: isShape ? normalizeStrokeWidth(width) : width,
      points: points,
      brush: _tool == StrokeTool.pen && !isShape ? _brush : null,
      shape: isShape,
    );
  }

  List<ActiveStroke> _remoteActive = const [];

  /// Strokes other members are drawing right now, in arrival order; painted
  /// over the ink, under this device's own stroke.
  List<ActiveStroke> get remoteActive => _remoteActive;

  /// Replaces [remoteActive] and repaints.
  void setRemoteActive(List<ActiveStroke> strokes) {
    if (strokes.isEmpty && _remoteActive.isEmpty) return;
    _remoteActive = List.unmodifiable(strokes);
    _paintSignal.ping();
  }

  void setTool(StrokeTool tool) {
    eyedropper.cancel();
    if (tool == _tool) return;
    _useTool(tool);
    notifyListeners();
  }

  void _useTool(StrokeTool tool) {
    // The finger was drawing something else.
    if (_shapeFrom != null) strokeCancel();
    _tool = tool;
    if (tool != StrokeTool.eraser) _inkTool = tool;
  }

  /// Picks what to draw, and the pen or the marker to draw it with, whichever
  /// was in use last. Null for lines by hand, with the brush there was.
  void setShape(CanvasShape? shape) {
    eyedropper.cancel();
    if (shape == _shape && _tool != StrokeTool.eraser) return;
    _useTool(_inkTool);
    _shape = shape;
    notifyListeners();
  }

  /// Picks the brush of the pen, and the pen with it.
  void setBrush(String? brush) {
    eyedropper.cancel();
    if (brush == _brush && _tool == StrokeTool.pen) return;
    _brush = brush;
    _useTool(StrokeTool.pen);
    notifyListeners();
  }

  /// Picks a colour; picking one while erasing switches back to the pen.
  void setColor(Color color) {
    eyedropper.cancel();
    final opaque = color.withAlpha(0xFF);
    if (opaque == _color && _tool != StrokeTool.eraser) return;
    _color = opaque;
    if (_tool == StrokeTool.eraser) _useTool(StrokeTool.pen);
    notifyListeners();
  }

  /// Sets the current tool's brush size (clamped to the allowed range).
  void setWidth(double width) {
    final clamped = width.clamp(
      CanvasSpace.minStrokeWidth,
      CanvasSpace.maxStrokeWidth,
    );
    if (clamped == _widths[_tool]) return;
    _widths[_tool] = clamped;
    notifyListeners();
  }

  void undo() {
    if (!canUndo) return;
    document.undo();
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    document.redo();
    notifyListeners();
  }

  /// Call after changing [document] from outside (loading, saving,
  /// restoring a draft, other members' strokes).
  void documentChanged() => notifyListeners();

  /// Drops the stroke under the finger, if any (drawing was turned off).
  void cancelActiveStroke() => strokeCancel();

  void setViewportSize(Size size, {double inset = 0}) {
    if (size == _viewport.size && inset == _viewport.inset) return;
    _viewport = _viewport.size.isEmpty || inset != _viewport.inset
        ? CanvasViewport(size: size, inset: inset, canvasSize: canvasSize)
        : _viewport.resized(size);
    _paintSignal.ping();
  }

  /// Zooms by [factor] around [focal] (mouse wheel, tests).
  void zoomBy(double factor, Offset focal) {
    _viewport = _viewport.zoomedAt(_viewport.zoom * factor, focal);
    _paintSignal.ping();
  }

  // --- CanvasGestureTarget -------------------------------------------------

  @override
  void strokeStart(Offset position) {
    if (!drawingEnabled) return;
    if (eyedropper.isActive) return eyedropper.fingerDown(position);
    final p = _viewport.toLogical(position);
    _lastRaw = p;
    if (drawsShapes) {
      // Nothing to see before the finger has moved.
      _shapeFrom = p;
      _activeId = _newId();
      return;
    }
    // One decimal, like saved points, so other members who get these
    // points prepare exactly the same strokes from them.
    _active = [roundToTenth(p.dx), roundToTenth(p.dy)];
    _activeId = _newId();
    _paintSignal.ping();
    strokeListener?.localStrokeStarted(activeStroke!);
  }

  @override
  void strokeUpdate(Offset position) {
    if (eyedropper.isActive) return eyedropper.fingerMoved(position);
    if (_shapeFrom != null) {
      _lastRaw = _viewport.toLogical(position);
      _outlineShape();
      _paintSignal.ping();
      return;
    }
    final points = _active;
    if (points == null) return;
    final raw = _viewport.toLogical(position);
    _lastRaw = raw;
    final last = Offset(points[points.length - 2], points.last);
    final next = Offset.lerp(raw, last, streamline)!;
    if ((next - last).distance < minPointDistance) return;
    points
      ..add(roundToTenth(next.dx))
      ..add(roundToTenth(next.dy));
    _paintSignal.ping();
    strokeListener?.localStrokePointsAdded(activeStroke!);
  }

  /// Where the shape under the finger is now. None when it is too small.
  void _outlineShape() => _active = shapePoints(
    _shape!,
    _shapeFrom!,
    _lastRaw!,
    width: normalizeStrokeWidth(width),
    canvas: canvasSize,
  );

  void _endShape() {
    // The width may have changed since the finger moved last.
    _outlineShape();
    final ended = activeStroke;
    _dropActive();
    _paintSignal.ping();
    if (ended == null) return;
    final pieces = document.addLine([
      Stroke(
        id: ended.id,
        tool: ended.tool,
        color: ended.color,
        width: ended.width,
        points: ended.points,
        shape: true,
      ),
    ]);
    strokeListener?.localStrokeEnded(ended, pieces);
    notifyListeners();
  }

  void _dropActive() {
    _active = null;
    _activeId = null;
    _shapeFrom = null;
  }

  @override
  void strokeEnd() {
    if (eyedropper.isActive) return eyedropper.fingerUp();
    if (_shapeFrom != null) return _endShape();
    final points = _active;
    final id = _activeId;
    if (points == null || id == null) return;
    // End where the finger lifted, not where the smoothing lagged behind.
    final raw = _lastRaw;
    if (raw != null && points.length >= 4) {
      final last = Offset(points[points.length - 2], points.last);
      if ((raw - last).distance >= minPointDistance) {
        points
          ..add(roundToTenth(raw.dx))
          ..add(roundToTenth(raw.dy));
      }
    }
    final ended = activeStroke!;
    _dropActive();
    var lastId = id;
    final pieces = document.addLine(
      strokesFromPoints(
        id: id,
        tool: _tool,
        color: _color,
        width: width,
        points: points,
        brush: ended.brush,
        newId: () => lastId = pieceIdAfter(lastId),
        canvas: canvasSize,
      ),
    );
    strokeListener?.localStrokeEnded(ended, pieces);
    _paintSignal.ping();
    notifyListeners();
  }

  @override
  void strokeCancel() {
    if (eyedropper.isActive) return eyedropper.cancel();
    final id = _activeId;
    if (id == null) return;
    final wasShape = _shapeFrom != null;
    _dropActive();
    _paintSignal.ping();
    // Nobody was told about a shape.
    if (!wasShape) strokeListener?.localStrokeCancelled(id);
  }

  @override
  bool get secondFingerCancels => _shapeFrom != null || eyedropper.isActive;

  @override
  void transformStart(Offset focal, double span) {
    _transforming = true;
    _transformStart = _viewport;
    _transformFocal = focal;
    _transformSpan = span;
  }

  @override
  void transformUpdate(Offset focal, double span) {
    final start = _transformStart;
    if (start == null) return;
    _viewport = CanvasViewport.pinch(
      start: start,
      startFocal: _transformFocal,
      startSpan: _transformSpan,
      focal: focal,
      span: span,
    );
    _paintSignal.ping();
  }

  @override
  void transformEnd() {
    _transforming = false;
    _transformStart = null;
    // Lets the painter rasterize the zoomed view sharply.
    _paintSignal.ping();
  }

  @override
  void dispose() {
    strokeListener = null;
    eyedropper.dispose();
    _paintSignal.dispose();
    super.dispose();
  }
}
