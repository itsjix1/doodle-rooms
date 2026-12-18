import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// A colour of the drawing palette with its name for screen readers.
class PaletteColor {
  const PaletteColor(this.color, this.name);

  final Color color;
  final String Function(AppLocalizations l10n) name;
}

/// The eight brand colours offered for drawing, black and white included.
final List<PaletteColor> kDrawingPalette = [
  PaletteColor(AppColors.ink, (l10n) => l10n.colorBlack),
  PaletteColor(AppColors.white, (l10n) => l10n.colorWhite),
  PaletteColor(AppColors.pink, (l10n) => l10n.colorPink),
  PaletteColor(AppColors.orange, (l10n) => l10n.colorOrange),
  PaletteColor(AppColors.mustard, (l10n) => l10n.colorMustard),
  PaletteColor(AppColors.teal, (l10n) => l10n.colorTeal),
  PaletteColor(AppColors.lavender, (l10n) => l10n.colorLavender),
  PaletteColor(AppColors.lavenderDark, (l10n) => l10n.colorPurple),
];

bool isPaletteColor(Color color) =>
    kDrawingPalette.any((entry) => entry.color.toARGB32() == color.toARGB32());
