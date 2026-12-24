import 'dart:math' as math;
import 'dart:ui';

/// What the canvas does with the pointers on it. Implemented by the canvas
/// controller; [CanvasGestureTracker] decides when to call what.
abstract interface class CanvasGestureTarget {
  /// A finger went down to draw at [position] (screen coordinates).
  void strokeStart(Offset position);
  void strokeUpdate(Offset position);

  /// The finger lifted: keep the stroke.
  void strokeEnd();

  /// Throw the stroke away (it was the start of a two-finger gesture, or
  /// the system cancelled the touch).
  void strokeCancel();

  /// Two fingers went down [span] apart around [focal].
  void transformStart(Offset focal, double span);
  void transformUpdate(Offset focal, double span);
  void transformEnd();

  /// Whether a second finger always means that what the first one is doing is
  /// to be thrown away, however long it has been down.
  bool get secondFingerCancels;
}

/// Turns raw pointer events into drawing and two-finger pan and zoom, with
/// no stray marks from palms or a second finger:
///
/// - One finger draws. The stroke is only kept when the finger lifts.
/// - A second finger that lands soon after the first (within
///   [twoFingerWindow], and before the first moved [twoFingerSlop]
///   pixels) turns the touch into pan and zoom and throws the stroke away.
/// - A second finger that lands later, while a stroke is well under way, is
///   treated as an accidental touch (a palm) and ignored, unless
///   [CanvasGestureTarget.secondFingerCancels].
/// - Touches reporting a contact radius above [palmRadius] are ignored.
/// - After pan and zoom nothing draws until every finger has lifted.
/// - A cancelled pointer (the system decided it was a palm, or took the
///   gesture) cancels the stroke.
class CanvasGestureTracker {
  CanvasGestureTracker(
    this.target, {
    this.twoFingerWindow = const Duration(milliseconds: 250),
    this.twoFingerSlop = 24,
    this.palmRadius = 36,
  });

  final CanvasGestureTarget target;
  final Duration twoFingerWindow;
  final double twoFingerSlop;
  final double palmRadius;

  _Mode _mode = _Mode.idle;

  /// Pointers that are down and take part in the gesture, by id.
  final Map<int, Offset> _active = {};

  /// Pointers that are down but ignored (palms, extra fingers).
  final Set<int> _ignored = {};

  int? _drawingPointer;
  Duration _strokeStartTime = Duration.zero;
  Offset _strokeStartPosition = Offset.zero;
  double _strokeTravel = 0;

  bool get isDrawing => _mode == _Mode.drawing;
  bool get isTransforming => _mode == _Mode.transforming;

  void pointerDown(
    int pointer,
    Offset position, {
    Duration timestamp = Duration.zero,
    double radius = 0,
  }) {
    if (radius > palmRadius) {
      _ignored.add(pointer);
      return;
    }
    switch (_mode) {
      case _Mode.idle:
        _active[pointer] = position;
        _drawingPointer = pointer;
        _strokeStartTime = timestamp;
        _strokeStartPosition = position;
        _strokeTravel = 0;
        _mode = _Mode.drawing;
        target.strokeStart(position);
      case _Mode.drawing:
        final young =
            timestamp - _strokeStartTime < twoFingerWindow &&
            _strokeTravel < twoFingerSlop;
        if (!young && !target.secondFingerCancels) {
          _ignored.add(pointer);
          return;
        }
        target.strokeCancel();
        _drawingPointer = null;
        _active[pointer] = position;
        _mode = _Mode.transforming;
        final (focal, span) = _focalAndSpan();
        target.transformStart(focal, span);
      case _Mode.transforming:
      case _Mode.blocked:
        _ignored.add(pointer);
    }
  }

  void pointerMove(int pointer, Offset position) {
    if (!_active.containsKey(pointer)) return;
    _active[pointer] = position;
    switch (_mode) {
      case _Mode.drawing:
        _strokeTravel = math.max(
          _strokeTravel,
          (position - _strokeStartPosition).distance,
        );
        target.strokeUpdate(position);
      case _Mode.transforming:
        final (focal, span) = _focalAndSpan();
        target.transformUpdate(focal, span);
      case _Mode.idle:
      case _Mode.blocked:
        break;
    }
  }

  void pointerUp(int pointer) => _release(pointer, cancelled: false);

  void pointerCancel(int pointer) => _release(pointer, cancelled: true);

  void _release(int pointer, {required bool cancelled}) {
    if (_ignored.remove(pointer)) return;
    if (_active.remove(pointer) == null) return;
    switch (_mode) {
      case _Mode.drawing:
        if (pointer == _drawingPointer) {
          cancelled ? target.strokeCancel() : target.strokeEnd();
          _drawingPointer = null;
          _mode = _active.isEmpty ? _Mode.idle : _Mode.blocked;
        }
      case _Mode.transforming:
        target.transformEnd();
        _mode = _active.isEmpty ? _Mode.idle : _Mode.blocked;
      case _Mode.blocked:
        if (_active.isEmpty) _mode = _Mode.idle;
      case _Mode.idle:
        break;
    }
  }

  (Offset, double) _focalAndSpan() {
    final points = _active.values.take(2).toList();
    if (points.length < 2) return (points.first, 0);
    return ((points[0] + points[1]) / 2, (points[0] - points[1]).distance);
  }
}

enum _Mode { idle, drawing, transforming, blocked }
