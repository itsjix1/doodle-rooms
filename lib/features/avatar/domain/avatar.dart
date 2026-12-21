import 'package:flutter/foundation.dart';

import '../../canvas/domain/stroke.dart';
import 'avatar_preset.dart';

enum AvatarKind { none, preset, drawn }

/// How a user is shown next to their name: a picture of the app, their own
/// drawing, or nothing but their colour and initial ([none]).
///
/// The colour is not part of it: it is always there to fall back to.
@immutable
class Avatar {
  const Avatar._(this.kind, {this.preset, this.strokes = const []});

  const Avatar.preset(AvatarPreset preset)
    : this._(AvatarKind.preset, preset: preset);

  /// [strokes] as prepared by `AvatarDrawing`.
  const Avatar.drawn(List<Stroke> strokes)
    : this._(AvatarKind.drawn, strokes: strokes);

  /// Reads the avatar columns of a row. Anything this version of the app
  /// cannot show (a server without avatars, a newer design, a broken
  /// drawing) gives [none].
  factory Avatar.fromJson(Map<String, dynamic> json) {
    switch (json['avatar_kind']) {
      case 'preset':
        final preset = AvatarPreset.fromId(json['avatar_preset']);
        return preset == null ? none : Avatar.preset(preset);
      case 'drawn':
        final strokes = _strokesFromJson(json['avatar_strokes']);
        return strokes.isEmpty ? none : Avatar.drawn(strokes);
      default:
        return none;
    }
  }

  static const Avatar none = Avatar._(AvatarKind.none);

  final AvatarKind kind;

  /// Set for [AvatarKind.preset].
  final AvatarPreset? preset;

  /// Set for [AvatarKind.drawn], on a square canvas of `kAvatarCanvas`.
  final List<Stroke> strokes;

  @override
  bool operator ==(Object other) =>
      other is Avatar &&
      other.kind == kind &&
      other.preset == preset &&
      listEquals(other.strokes, strokes);

  @override
  int get hashCode => Object.hash(kind, preset, strokes.length);
}

/// Avatars are stored without stroke ids; they only have to differ within one
/// drawing. Empty when anything is wrong with it.
List<Stroke> _strokesFromJson(Object? json) {
  if (json is! List) return const [];
  try {
    return List.unmodifiable([
      for (final (index, raw) in json.indexed)
        _strokeFromJson(raw as Map, 'avatar-$index'),
    ]);
  } on Object {
    // A wrong type anywhere in the drawing.
    return const [];
  }
}

Stroke _strokeFromJson(Map<dynamic, dynamic> raw, String id) {
  final points = raw['points'] as List;
  if (points.isEmpty || points.length.isOdd) {
    throw const FormatException('Points come in pairs');
  }
  return Stroke.fromJson({...raw.cast<String, dynamic>(), 'id': id});
}
