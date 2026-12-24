import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../domain/board_pixels.dart';

/// Picks a colour from what is on the canvas: while it [isActive], a finger
/// looks for one instead of drawing, and lifting it picks the one under it.
///
/// It only looks at a picture of the canvas ([pixels]), which whoever shows the
/// canvas keeps up to date. Listeners are told when the finger moves or the
/// picture changes.
class Eyedropper extends ChangeNotifier {
  Eyedropper({required this.onPicked, required this.onActiveChanged});

  final void Function(Color color) onPicked;
  final VoidCallback onActiveChanged;

  bool get isActive => _isActive;
  bool _isActive = false;

  /// Where the finger is, on the screen of the canvas. Null when there is none.
  Offset? get position => _position;
  Offset? _position;

  BoardPixels? get pixels => _pixels;
  BoardPixels? _pixels;

  /// The finger lifted before there was a picture to look at.
  bool _isWaiting = false;

  /// The colour under the finger, once it is known.
  Color? get color => switch ((_position, _pixels)) {
    (final position?, final pixels?) => pixels.colorAt(position),
    _ => null,
  };

  void start() {
    if (_isActive) return;
    _isActive = true;
    _tell();
  }

  /// Goes back to drawing without picking a colour.
  void cancel() {
    if (!_isActive) return;
    _stop();
    _tell();
  }

  void _stop() {
    _isActive = false;
    _position = null;
    _pixels = null;
    _isWaiting = false;
  }

  void _tell() {
    onActiveChanged();
    notifyListeners();
  }

  /// A new picture; null when the old one is of another part of the canvas.
  void show(BoardPixels? pixels) {
    if (!_isActive || pixels == _pixels) return;
    _pixels = pixels;
    if (_isWaiting && pixels != null) return _pick();
    notifyListeners();
  }

  void fingerDown(Offset position) {
    if (!_isActive) return;
    _isWaiting = false;
    _position = position;
    notifyListeners();
  }

  void fingerMoved(Offset position) {
    // One that was down before does not count.
    if (_position == null || _isWaiting) return;
    _position = position;
    notifyListeners();
  }

  void fingerUp() {
    if (_position == null) return;
    if (_pixels == null) {
      _isWaiting = true;
    } else {
      _pick();
    }
  }

  void _pick() {
    final picked = color!;
    _stop();
    onPicked(picked);
    _tell();
  }
}
