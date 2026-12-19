import 'dart:math' as math;
import 'dart:ui';

import 'board_item.dart';

/// What the arrange mode does with the fingers on the canvas. Implemented by
/// the items layer; [ItemGestureTracker] decides when to call what. Positions
/// are screen coordinates unless it says otherwise.
abstract interface class ItemGestureTarget {
  /// The item under [position], the one on top first.
  String? itemAt(Offset position);

  /// Takes hold of an item; null when it cannot be moved now.
  ItemTransform? grab(String id);
  void moveItem(ItemTransform transform);
  void releaseItem();
  void cancelItem();

  /// A tap on an item, or next to every one (null).
  void tap(String? id);

  /// Two fingers on the canvas itself, or one that moves it: pan and zoom.
  void viewStart(Offset focal, double span);
  void viewUpdate(Offset focal, double span);
  void viewEnd();

  /// In logical canvas units.
  Offset toLogical(Offset position);
}

/// Turns pointer events into moving items and the view:
///
/// - One finger on an item moves it; a second finger anywhere then scales and
///   turns it around the point between them.
/// - Two fingers of which one is on an item do the same.
/// - One finger next to the items pans the view, two zoom it.
/// - A touch that does not move further than [slop] is a tap.
class ItemGestureTracker {
  ItemGestureTracker(this.target, {this.slop = 8});

  final ItemGestureTarget target;

  /// In screen pixels.
  final double slop;

  final Map<int, Offset> _fingers = {};
  _ItemMode _mode = _ItemMode.idle;

  // The touch so far, while it could still be a tap.
  Offset _downAt = Offset.zero;
  String? _downOn;

  // The item being moved, and where it was when the fingers last changed.
  ItemTransform _start = ItemTransform(center: Offset.zero);
  ItemTransform _now = ItemTransform(center: Offset.zero);
  Offset _startFocal = Offset.zero;
  double _startSpan = 0;
  double _startAngle = 0;

  void pointerDown(int pointer, Offset position) {
    // A third finger changes nothing.
    if (_fingers.length >= 2) return;
    _fingers[pointer] = position;
    switch (_mode) {
      case _ItemMode.idle:
        _mode = _ItemMode.undecided;
        _downAt = position;
        _downOn = target.itemAt(position);
      case _ItemMode.undecided:
        final id = _downOn ?? target.itemAt(position);
        if (id == null) {
          _startView();
        } else {
          _grab(id);
        }
      case _ItemMode.item:
        _rebase();
      case _ItemMode.view:
        target.viewEnd();
        _startView();
      case _ItemMode.blocked:
        break;
    }
  }

  void pointerMove(int pointer, Offset position) {
    if (!_fingers.containsKey(pointer)) return;
    _fingers[pointer] = position;
    if (_mode == _ItemMode.undecided) {
      if ((position - _downAt).distance <= slop) return;
      final id = _downOn;
      if (id == null) {
        _startView();
      } else {
        _grab(id);
      }
      // What the finger moved until now counts too, so nothing jumps.
    }
    switch (_mode) {
      case _ItemMode.item:
        final (focal, span, angle) = _logicalFingers();
        _now = _start.gesture(
          startFocal: _startFocal,
          focal: focal,
          scaleBy: _startSpan > 0 && span > 0 ? span / _startSpan : 1,
          rotateBy: _startSpan > 0 && span > 0 ? angle - _startAngle : 0,
        );
        target.moveItem(_now);
      case _ItemMode.view:
        final (focal, span) = _screenFingers();
        target.viewUpdate(focal, span);
      case _ItemMode.idle || _ItemMode.undecided || _ItemMode.blocked:
        break;
    }
  }

  void pointerUp(int pointer) => _lift(pointer, cancelled: false);

  void pointerCancel(int pointer) => _lift(pointer, cancelled: true);

  void _lift(int pointer, {required bool cancelled}) {
    if (_fingers.remove(pointer) == null) return;
    switch (_mode) {
      case _ItemMode.undecided:
        if (!cancelled) target.tap(_downOn);
        _mode = _ItemMode.idle;
      case _ItemMode.item:
        if (cancelled) {
          target.cancelItem();
          _mode = _fingers.isEmpty ? _ItemMode.idle : _ItemMode.blocked;
        } else if (_fingers.isEmpty) {
          target.releaseItem();
          _mode = _ItemMode.idle;
        } else {
          // Goes on with the other finger.
          _rebase();
        }
      case _ItemMode.view:
        target.viewEnd();
        _mode = _fingers.isEmpty ? _ItemMode.idle : _ItemMode.blocked;
      case _ItemMode.blocked:
        if (_fingers.isEmpty) _mode = _ItemMode.idle;
      case _ItemMode.idle:
        break;
    }
  }

  void _grab(String id) {
    final transform = target.grab(id);
    if (transform == null) {
      // Someone else has it: wait until every finger has lifted.
      _mode = _ItemMode.blocked;
      return;
    }
    _mode = _ItemMode.item;
    _now = transform;
    final moved = _fingers.length == 1 ? _downAt : null;
    _rebase();
    if (moved != null) _startFocal = target.toLogical(moved);
  }

  /// Starts measuring from where the item and the fingers are now.
  void _rebase() {
    _start = _now;
    final (focal, span, angle) = _logicalFingers();
    _startFocal = focal;
    _startSpan = span;
    _startAngle = angle;
  }

  void _startView() {
    _mode = _ItemMode.view;
    final (focal, span) = _screenFingers();
    target.viewStart(_fingers.length == 1 ? _downAt : focal, span);
  }

  (Offset, double) _screenFingers() {
    final points = _fingers.values.toList();
    // A span of 0 pans without zooming.
    if (points.length < 2) return (points.first, 0);
    return ((points[0] + points[1]) / 2, (points[0] - points[1]).distance);
  }

  (Offset, double, double) _logicalFingers() {
    final points = [for (final p in _fingers.values) target.toLogical(p)];
    if (points.length < 2) return (points.first, 0, 0);
    final line = points[1] - points[0];
    return (
      (points[0] + points[1]) / 2,
      line.distance,
      math.atan2(line.dy, line.dx),
    );
  }
}

enum _ItemMode { idle, undecided, item, view, blocked }
