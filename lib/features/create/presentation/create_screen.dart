import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';

/// Placeholder until board creation is built.
class CreateScreen extends StatelessWidget {
  const CreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: FloatingNavBar.reservedHeight),
        child: PlaceholderView(
          icon: Icons.brush_rounded,
          title: l10n.createScreenTitle,
          message: l10n.comingSoon,
          accentColor: AppColors.pink,
        ),
      ),
    );
  }
}
