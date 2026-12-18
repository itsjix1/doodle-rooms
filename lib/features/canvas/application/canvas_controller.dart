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

/// The stroke under the finger, in logical units.
class ActiveStroke {
  const ActiveStroke({
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
  });

  final StrokeTool tool;
  final Color color;
  final double width;
  final List<double> points;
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
  CanvasController({DrawingDocument? document, String Function()? newId})
    : document = document ?? DrawingDocument(),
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
  final String Function() _newId;

  final _PaintSignal _paintSignal = _PaintSignal();

  /// Fires on every change the painter needs (active stroke, viewport).
  Listenable get paintSignal => _paintSignal;

  StrokeTool _tool = StrokeTool.pen;
  Color _color = kDefaultInkColor;
  final Map<StrokeTool, double> _widths = Map.of(kDefaultStrokeWidths);

  StrokeTool get tool => _tool;
  Color get color => _color;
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

  bool get canUndo => !_historyLocked && document.canUndo;
  bool get canRedo => !_historyLocked && document.canRedo;

  /// False while the board is loading or closed: gestures still pan and
  /// zoom but draw nothing.
  bool drawingEnabled = true;

  CanvasViewport _viewport = CanvasViewport(size: Size.zero);
  CanvasViewport get viewport => _viewport;

  bool _transforming = false;
  bool get isTransforming => _transforming;
  CanvasViewport? _transformStart;
  Offset _transformFocal = Offset.zero;
  double _transformSpan = 0;

  List<double>? _active;
  Offset? _lastRaw;
  ActiveStroke? get activeStroke {
    final points = _active;
    if (points == null) return null;
    return ActiveStroke(
      tool: _tool,
      color: _color,
      width: width,
      points: points,
    );
  }

  void setTool(StrokeTool tool) {
    if (tool == _tool) return;
    _tool = tool;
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
  /// restoring a draft).
  void documentChanged() => notifyListeners();

  void setViewportSize(Size size, {double inset = 0}) {
    if (size == _viewport.size && inset == _viewport.inset) return;
    _viewport = _viewport.size.isEmpty || inset != _viewport.inset
        ? CanvasViewport(size: size, inset: inset)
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
    _active = [p.dx, p.dy];
    _paintSignal.ping();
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
      ..add(next.dx)
      ..add(next.dy);
    _paintSignal.ping();
  }

  @override
  void strokeEnd() {
    final points = _active;
    _active = null;
    if (points == null) return;
    // End where the finger lifted, not where the smoothing lagged behind.
    final raw = _lastRaw;
    if (raw != null && points.length >= 4) {
      final last = Offset(points[points.length - 2], points.last);
      if ((raw - last).distance >= minPointDistance) {
        points
          ..add(raw.dx)
          ..add(raw.dy);
      }
    }
    final width = normalizeStrokeWidth(this.width);
    for (final piece in prepareStrokePoints(points)) {
      document.add(
        Stroke(
          id: _newId(),
          tool: _tool,
          color: _color,
          width: width,
          points: piece,
        ),
      );
    }
    _paintSignal.ping();
    notifyListeners();
  }

  @override
  void strokeCancel() {
    if (_active == null) return;
    _active = null;
    _paintSignal.ping();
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
    _paintSignal.dispose();
    super.dispose();
  }
}
