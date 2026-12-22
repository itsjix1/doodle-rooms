// The stroke of version 1.3.1 (lib/features/canvas/domain/stroke.dart), as it was
// released, and how that version read a finished live stroke. Tests use it to
// see what phones that were not updated make of newer strokes. Do not change.

import 'dart:ui';

import 'package:flutter/foundation.dart';

enum StrokeTool {
  pen,
  marker,

  /// Clears the ink under it, never the paper.
  eraser,
}

/// One line on the canvas, in logical canvas units (see `CanvasSpace`).
///
/// [id] is generated on the device before the stroke is saved, so saving
/// it twice never creates two strokes. [seq] is the server order, set once
/// the stroke is saved.
@immutable
class Stroke {
  Stroke({
    required this.id,
    required this.tool,
    required Color color,
    required this.width,
    required List<double> points,
    this.seq,
  }) : assert(points.length >= 2 && points.length.isEven),
       // The eraser has no colour; keep one value so equal strokes compare
       // equal whatever was passed.
       color = tool == StrokeTool.eraser
           ? const Color(0xFF000000)
           : color.withAlpha(0xFF),
       points = List.unmodifiable(points);

  factory Stroke.fromJson(Map<String, dynamic> json) {
    final tool = StrokeTool.values.byName(json['tool'] as String);
    final color = json['color'] as String?;
    return Stroke(
      id: json['id'] as String,
      tool: tool,
      color: color == null ? const Color(0xFF000000) : colorFromHex(color),
      width: (json['width'] as num).toDouble(),
      points: [
        for (final value in json['points'] as List<dynamic>)
          (value as num).toDouble(),
      ],
      seq: (json['seq'] as num?)?.toInt(),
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

  final int? seq;

  bool get isSaved => seq != null;

  int get pointCount => points.length ~/ 2;

  Offset pointAt(int index) => Offset(points[index * 2], points[index * 2 + 1]);

  Stroke withSeq(int seq) => Stroke(
    id: id,
    tool: tool,
    color: color,
    width: width,
    points: points,
    seq: seq,
  );

  /// The shape `save_strokes` expects. [seq] is never sent; set
  /// [includeSeq] for local copies (drafts never have one).
  Map<String, dynamic> toJson({bool includeSeq = false}) => {
    'id': id,
    'tool': tool.name,
    if (tool != StrokeTool.eraser) 'color': colorToHex(color),
    'width': width,
    'points': points,
    if (includeSeq && seq != null) 'seq': seq,
  };

  @override
  bool operator ==(Object other) =>
      other is Stroke &&
      other.id == id &&
      other.tool == tool &&
      other.color == color &&
      other.width == width &&
      other.seq == seq &&
      listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(id, tool, color, width, seq, points.length);

  @override
  String toString() =>
      'Stroke($id, ${tool.name}, ${colorToHex(color)}, $width, '
      '$pointCount points, seq: $seq)';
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
