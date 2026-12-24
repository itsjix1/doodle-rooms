import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'stroke_brush.dart';

enum StrokeTool {
  pen,
  marker,

  /// Clears the ink under it, never the paper.
  eraser,
}

/// One line on the canvas, in logical canvas units (see `CanvasSpace`).
///
/// [id] is generated on the device before the stroke is saved, so saving
/// it twice never creates two strokes. [seq] is the order in which the server
/// saved them, set once the stroke is saved; [paintOrder] is the one they are
/// painted in, and has nothing to do with saving.
@immutable
class Stroke {
  Stroke({
    required this.id,
    required this.tool,
    required Color color,
    required this.width,
    required List<double> points,
    String? brush,
    bool shape = false,
    this.seq,
    this.paintOrder,
  }) : assert(points.length >= 2 && points.length.isEven),
       // The eraser has no colour; keep one value so equal strokes compare
       // equal whatever was passed.
       color = tool == StrokeTool.eraser
           ? const Color(0xFF000000)
           : color.withAlpha(0xFF),
       brush = tool == StrokeTool.pen && !shape ? brush : null,
       shape = shape && tool != StrokeTool.eraser,
       points = List.unmodifiable(points);

  factory Stroke.fromJson(Map<String, dynamic> json) {
    final tool = StrokeTool.values.byName(json['tool'] as String);
    final color = json['color'] as String?;
    final seq = (json['seq'] as num?)?.toInt();
    return Stroke(
      id: json['id'] as String,
      tool: tool,
      color: color == null ? const Color(0xFF000000) : colorFromHex(color),
      width: (json['width'] as num).toDouble(),
      points: [
        for (final value in json['points'] as List<dynamic>)
          (value as num).toDouble(),
      ],
      brush: parseBrushId(json['brush']),
      shape: json['shape'] == true,
      seq: seq,
      // Strokes were painted in the order of seq before there was another.
      paintOrder: parsePaintOrder(json['paint_order']) ?? seq,
    );
  }

  final String id;
  final StrokeTool tool;

  /// Opaque ink colour; the marker adds its own transparency when painted.
  final Color color;

  /// Brush diameter in logical units.
  final double width;

  /// Flat list [x1, y1, x2, y2, ...]; a single point is a dot.
  final List<double> points;

  /// Id of the brush of a pen stroke; null for a plain line. It may be one
  /// this version does not know, see [StrokeBrush.byId].
  final String? brush;

  /// Painted from point to point, with its corners (see `shapePoints`), and not
  /// smoothed like a line drawn by hand. Never of the eraser or with a [brush].
  final bool shape;

  final int? seq;

  /// Place in the painting order of its canvas, from 1 on: see
  /// [comparePaintOrder]. Null until the stroke is in a `DrawingDocument`.
  final int? paintOrder;

  bool get isSaved => seq != null;

  int get pointCount => points.length ~/ 2;

  Offset pointAt(int index) => Offset(points[index * 2], points[index * 2 + 1]);

  Stroke withSeq(int seq) => _with(seq: seq, paintOrder: paintOrder);

  Stroke withPaintOrder(int order) => _with(seq: seq, paintOrder: order);

  /// This stroke as if it had never been saved.
  Stroke withoutSeq() => _with(seq: null, paintOrder: paintOrder);

  Stroke _with({required int? seq, required int? paintOrder}) => Stroke(
    id: id,
    tool: tool,
    color: color,
    width: width,
    points: points,
    brush: brush,
    shape: shape,
    seq: seq,
    paintOrder: paintOrder,
  );

  /// The shape `save_strokes` expects, and that of drafts and live messages.
  /// [seq] is never sent; set [includeSeq] for local copies.
  Map<String, dynamic> toJson({bool includeSeq = false}) => {
    'id': id,
    'tool': tool.name,
    if (tool != StrokeTool.eraser) 'color': colorToHex(color),
    'width': width,
    'points': points,
    // Left out of a plain stroke. Versions without brushes ignore it.
    'brush': ?brush,
    // The same. They draw it like a line drawn by hand.
    if (shape) 'shape': true,
    // Versions up to 1.3.1 ignore it.
    'paint_order': ?paintOrder,
    if (includeSeq && seq != null) 'seq': seq,
  };

  @override
  bool operator ==(Object other) =>
      other is Stroke &&
      other.id == id &&
      other.tool == tool &&
      other.color == color &&
      other.width == width &&
      other.brush == brush &&
      other.shape == shape &&
      other.seq == seq &&
      other.paintOrder == paintOrder &&
      listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(
    id,
    tool,
    color,
    width,
    brush,
    shape,
    seq,
    paintOrder,
    points.length,
  );

  @override
  String toString() =>
      'Stroke($id, ${tool.name}${shape ? ' shape' : ''}, '
      '${colorToHex(color)}, $width, '
      '$pointCount points, seq: $seq, order: $paintOrder)';
}

/// The order strokes are painted in, the same on every device. Two have the
/// same [Stroke.paintOrder] when neither author had the other's yet, or when
/// they are pieces of one line (see [pieceIdAfter]). Both need one.
int comparePaintOrder(Stroke a, Stroke b) {
  final byOrder = a.paintOrder!.compareTo(b.paintOrder!);
  return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
}

/// [strokes], as the server returned them (by seq), as they are painted.
List<Stroke> inPaintOrder(Iterable<Stroke> strokes) =>
    List.unmodifiable(strokes.toList()..sort(comparePaintOrder));

/// The paint order in a message, a draft or a row; null when there is none or
/// it makes no sense.
int? parsePaintOrder(Object? value) =>
    value is int && value >= 1 ? value : null;

/// The id of the piece after the one with [id] (a UUID) of a line that is
/// split. The pieces have the same paint order; as their ids follow each other,
/// nothing gets between them.
String pieceIdAfter(String id) {
  final number = BigInt.parse(id.replaceAll('-', ''), radix: 16) + BigInt.one;
  final hex = number.toRadixString(16).padLeft(32, '0');
  return [
    for (final (from, to) in const [
      (0, 8),
      (8, 12),
      (12, 16),
      (16, 20),
      (20, 32),
    ])
      hex.substring(from, to),
  ].join('-');
}

/// `#RRGGBB` in upper case; alpha is dropped.
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Parses `#RRGGBB` (any case) into an opaque colour.
Color colorFromHex(String hex) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex);
  if (match == null) throw FormatException('Not a #RRGGBB colour', hex);
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}
