import 'package:material_ui/material_ui.dart';

/// Brand palette.
///
/// Contrast rules (WCAG AA):
/// - Use [ink] for text on [pink], [mustard], [lavender], [lavenderDark]
///   and [orange].
/// - Use [white] for text on [teal] and [ink].
/// - [mutedText] is only for text on [background] or [surface].
abstract final class AppColors {
  static const Color background = Color(0xFFFBF6E4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color white = Color(0xFFFFFFFF);

  static const Color pink = Color(0xFFF07C9B);
  static const Color mustard = Color(0xFFF5B947);
  static const Color lavender = Color(0xFFB9AEF5);
  static const Color lavenderDark = Color(0xFF9B8CF0);
  static const Color teal = Color(0xFF2F7A68);
  static const Color orange = Color(0xFFF5913E);

  static const Color ink = Color(0xFF1E1E24);
  static const Color mutedText = Color(0xFF5C5A52);

  /// Icon colour for unselected items on [ink] backgrounds.
  static const Color onInkMuted = Color(0xB3FFFFFF);

  /// Hairline borders on [background] and [surface].
  static const Color outline = Color(0xFFE9E1C6);

  static const Color error = Color(0xFFB3261E);
}
