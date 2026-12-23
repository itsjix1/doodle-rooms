import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../avatar/domain/avatar.dart';

/// The signed-in user's profile, as the app needs it.
///
/// birth_date is intentionally not part of this model: only the account
/// screen reads it (see `Account`).
class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    this.avatar = Avatar.none,
    this.language,
    this.frame,
    this.title,
    this.discoverable,
  });

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    username: json['username'] as String,
    displayName: json['display_name'] as String,
    avatarColor: parseHexColor(json['avatar_color'] as String?),
    avatar: Avatar.fromJson(json),
    language: json['language'] as String?,
    frame: json['equipped_frame'] as String?,
    title: json['equipped_title'] as String?,
    discoverable: json['discoverable'] as bool?,
  );

  /// Columns to select for [Profile.fromJson].
  static const String columns =
      'id, username, display_name, avatar_color, '
      'avatar_kind, avatar_preset, avatar_strokes, language, '
      'equipped_frame, equipped_title, discoverable';

  final String id;
  final String username;
  final String displayName;
  final Color avatarColor;
  final Avatar avatar;

  /// Language code the user chose in the app; null when they never did.
  final String? language;

  /// Ids of the frame and the title the user wears.
  final String? frame;
  final String? title;

  /// Whether others find the user by searching their name. Null when they were
  /// not asked yet, which counts as no.
  final bool? discoverable;
}

/// Parses `#RRGGBB`; falls back to the default avatar colour.
Color parseHexColor(String? hex) {
  if (hex == null) return AppColors.lavender;
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  if (match == null) return AppColors.lavender;
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}
