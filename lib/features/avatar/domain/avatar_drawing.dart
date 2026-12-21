import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../canvas/domain/stroke.dart';
import '../../canvas/domain/stroke_points.dart';
import 'avatar.dart';

/// The canvas of a drawn avatar in logical units: square, and as wide as that
/// of a board, so that the brushes feel the same.
const Size kAvatarCanvas = Size.square(1080);

/// Limits of the server (see `supabase/migrations/*_avatars.sql`).
const int kAvatarMaxStrokes = 200;
const int kAvatarMaxPoints = 2000;
const int kAvatarMaxBytes = 24576;

/// Avatars are shown small: points this close to the line are not missed.
const double _simplifyTolerance = 1.5;

/// A drawing made smaller for being an avatar: lines simplified and whole
/// coordinates.
@immutable
class AvatarDrawing {
  AvatarDrawing(Iterable<Stroke> drawn)
    : strokes = List.unmodifiable(drawn.map(_compact));

  final List<Stroke> strokes;

  Avatar get avatar => Avatar.drawn(strokes);

  bool get isEmpty => strokes.isEmpty;

  /// How much of the limits it uses; it can be saved up to 1.
  late final double fill = [
    strokes.length / kAvatarMaxStrokes,
    strokes.fold(0, (sum, s) => sum + s.pointCount) / kAvatarMaxPoints,
    avatarBytes(strokes) / kAvatarMaxBytes,
  ].reduce(math.max);

  bool get fits => fill <= 1;

  static Stroke _compact(Stroke stroke) {
    final simple = simplifyPoints(stroke.points, tolerance: _simplifyTolerance);
    final points = <double>[];
    for (var i = 0; i < simple.length; i += 2) {
      final x = simple[i].roundToDouble();
      final y = simple[i + 1].roundToDouble();
      final n = points.length;
      if (n >= 2 && points[n - 2] == x && points[n - 1] == y) continue;
      points
        ..add(x)
        ..add(y);
    }
    return Stroke(
      id: stroke.id,
      tool: stroke.tool,
      color: stroke.color,
      width: stroke.width,
      points: points,
    );
  }
}

/// The shape `set_avatar` expects.
List<Map<String, dynamic>> avatarStrokesToJson(List<Stroke> strokes) => [
  for (final stroke in strokes)
    {
      'tool': stroke.tool.name,
      if (stroke.tool != StrokeTool.eraser) 'color': colorToHex(stroke.color),
      'width': _short(stroke.width),
      'points': [for (final value in stroke.points) _short(value)],
    },
];

/// `8` instead of `8.0`.
num _short(double value) =>
    value == value.truncateToDouble() ? value.toInt() : value;

/// The size of [strokes] as the server measures it: the text of a jsonb
/// value, which has a space after every comma and colon.
@visibleForTesting
int avatarBytes(List<Stroke> strokes) {
  final json = jsonEncode(avatarStrokesToJson(strokes));
  return json.length +
      ','.allMatches(json).length +
      ':'.allMatches(json).length;
}
