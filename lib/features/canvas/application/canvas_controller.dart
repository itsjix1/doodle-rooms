import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/canvas_gestures.dart';
import '../domain/canvas_space.dart';
import '../domain/drawing_document.dart';
import '../domain/stroke.dart';
import '../domain/stroke_points.dart';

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
  });

  final String id;
  final StrokeTool tool;
  final Color color;
  final double width;
  final List<double> points;

  /// Id of the brush of a pen stroke; null for a plain line.
  final String? brush;
}

/// Told about the stroke being drawn on this device, to stream it to the
/// other members.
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
  Color _color = kDefaultInkColor;
  final Map<StrokeTool, double> _widths = Map.of(kDefaultStrokeWidths);

  StrokeTool get tool => _tool;
  Color get color => _color;

  /// Id of the brush the pen draws with; null for a plain line. The other
  /// tools have none.
  String? get brush => _brush;
  String? _brush;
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
  /// zoom but draw nothing.
  bool drawingEnabled = true;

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
  ActiveStroke? get activeStroke {
    final points = _active;
    final id = _activeId;
    if (points == null || id == null) return null;
    return ActiveStroke(
      id: id,
      tool: _tool,
      color: _color,
      width: width,
      points: points,
      brush: _tool == StrokeTool.pen ? _brush : null,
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
    if (tool == _tool) return;
    _tool = tool;
    notifyListeners();
  }

  /// Picks the brush of the pen, and the pen with it.
  void setBrush(String? brush) {
    if (brush == _brush && _tool == StrokeTool.pen) return;
    _brush = brush;
    _tool = StrokeTool.pen;
    notifyListeners();
  }

  /// Picks a colour; picking one while erasing switches back to the pen.
  void setColor(Color color) {
    final opaque = color.withAlpha(0xFF);
    if (opaque == _color && _tool != StrokeTool.eraser) return;
    _color = opaque;
    if (_tool == StrokeTool.eraser) _tool = StrokeTool.pen;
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
    final p = _viewport.toLogical(position);
    _lastRaw = p;
    // One decimal, like saved points, so other members who get these
    // points prepare exactly the same strokes from them.
    _active = [roundToTenth(p.dx), roundToTenth(p.dy)];
    _activeId = _newId();
    _paintSignal.ping();
    strokeListener?.localStrokeStarted(activeStroke!);
  }

  @override
  void strokeUpdate(Offset position) {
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

  @override
  void strokeEnd() {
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
    _active = null;
    _activeId = null;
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
    final id = _activeId;
    if (_active == null || id == null) return;
    _active = null;
    _activeId = null;
    _paintSignal.ping();
    strokeListener?.localStrokeCancelled(id);
  }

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
    _paintSignal.dispose();
    super.dispose();
  }
}
