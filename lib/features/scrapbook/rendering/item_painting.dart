import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart' as intl;

import '../domain/board_item.dart';

/// Longest side of an image at scale 1, in logical canvas units.
const double kImageBaseSide = 480;

/// White edge around an image, like a printed photo.
const double _photoEdge = 12;

/// Widest line of a note at scale 1.
const double _noteMaxWidth = 560;
const double _paperPadding = 32;
const Color _paperColor = Color(0xFFFFF3B8);
const Color _shadowColor = Color(0x331E1E24);

double _fontSize(NoteSize size) => switch (size) {
  NoteSize.small => 34,
  NoteSize.medium => 52,
  NoteSize.large => 80,
};

/// The text direction a note reads in, from its letters and not from the
/// app's language.
TextDirection noteDirection(String text) =>
    intl.Bidi.detectRtlDirectionality(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// Lays out and paints items, on the screen and into exported images alike,
/// so both always look the same. Works in logical canvas units.
class ItemPainting {
  final Map<NoteContent, TextPainter> _notes = {};

  TextPainter _layout(NoteContent note) {
    final cached = _notes[note];
    if (cached != null) return cached;
    if (_notes.length > 300) clear();
    final painter = TextPainter(
      text: TextSpan(
        text: note.text,
        style: TextStyle(
          fontFamily: 'ReadexPro',
          fontSize: _fontSize(note.size),
          height: 1.35,
          fontWeight: FontWeight.w500,
          color: note.color,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: noteDirection(note.text),
    )..layout(maxWidth: _noteMaxWidth);
    return _notes[note] = painter;
  }

  void clear() {
    for (final painter in _notes.values) {
      painter.dispose();
    }
    _notes.clear();
  }

  /// Size at scale 1.
  Size sizeOf(ItemContent content) {
    switch (content) {
      case ImageContent(:final width, :final height):
        final ratio = kImageBaseSide / math.max(width, height);
        return Size(
          width * ratio + 2 * _photoEdge,
          height * ratio + 2 * _photoEdge,
        );
      case final NoteContent note:
        final text = _layout(note).size;
        final padding = note.paper ? _paperPadding : 8.0;
        return Size(text.width + 2 * padding, text.height + 2 * padding);
    }
  }

  /// Whether [point] is on an item of [content] placed at [transform], or
  /// within [slop] of it (both in logical units).
  bool hits(
    ItemContent content,
    ItemTransform transform,
    Offset point, {
    double slop = 0,
  }) {
    final d = point - transform.center;
    final cos = math.cos(-transform.rotation);
    final sin = math.sin(-transform.rotation);
    final local = Offset(d.dx * cos - d.dy * sin, d.dx * sin + d.dy * cos);
    final half = sizeOf(content) * transform.scale / 2;
    return local.dx.abs() <= half.width + slop &&
        local.dy.abs() <= half.height + slop;
  }

  /// Runs [paint] with the origin at the item's centre, scaled and turned.
  void _placed(Canvas canvas, ItemTransform transform, VoidCallback paint) {
    canvas
      ..save()
      ..translate(transform.center.dx, transform.center.dy)
      ..rotate(transform.rotation)
      ..scale(transform.scale);
    paint();
    canvas.restore();
  }

  /// Paints an item. An image that is not loaded yet is [image] null.
  void paint(
    Canvas canvas,
    ItemContent content,
    ItemTransform transform, {
    ui.Image? image,
    double opacity = 1,
  }) {
    final rect = Offset.zero & sizeOf(content);
    final centered = rect.shift(-rect.center);
    _placed(canvas, transform, () {
      if (opacity < 1) {
        canvas.saveLayer(
          centered.inflate(20),
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
        );
      }
      switch (content) {
        case ImageContent():
          _paintImage(canvas, centered, image);
        case final NoteContent note:
          _paintNote(canvas, centered, note);
      }
      if (opacity < 1) canvas.restore();
    });
  }

  void _shadow(Canvas canvas, RRect shape) => canvas.drawRRect(
    shape.shift(const Offset(0, 5)),
    Paint()
      ..color = _shadowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
  );

  void _paintImage(Canvas canvas, Rect rect, ui.Image? image) {
    final frame = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    _shadow(canvas, frame);
    canvas.drawRRect(frame, Paint()..color = const Color(0xFFFFFFFF));
    final inner = rect.deflate(_photoEdge);
    if (image == null) {
      canvas.drawRect(inner, Paint()..color = const Color(0xFFEDE8D5));
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      inner,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _paintNote(Canvas canvas, Rect rect, NoteContent note) {
    if (note.paper) {
      final shape = RRect.fromRectAndRadius(rect, const Radius.circular(10));
      _shadow(canvas, shape);
      canvas.drawRRect(shape, Paint()..color = _paperColor);
    }
    final text = _layout(note);
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
  }

  /// The corners of an item, for outlines drawn around it.
  List<Offset> cornersOf(
    ItemContent content,
    ItemTransform transform, {
    double outset = 0,
  }) {
    final half = sizeOf(content) * transform.scale / 2;
    final cos = math.cos(transform.rotation);
    final sin = math.sin(transform.rotation);
    Offset corner(double sx, double sy) {
      final x = sx * (half.width + outset);
      final y = sy * (half.height + outset);
      return transform.center + Offset(x * cos - y * sin, x * sin + y * cos);
    }

    return [corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1)];
  }
}
