import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';

/// Placeholder until joining a room is built.
class JoinScreen extends StatelessWidget {
  const JoinScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        // Also shown when the screen was opened directly (for example after
        // signing in from the account gate), where there is nothing to pop.
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Text(l10n.joinScreenTitle),
      ),
      body: PlaceholderView(
        icon: Icons.meeting_room_rounded,
        title: l10n.joinScreenTitle,
        message: l10n.comingSoon,
        accentColor: AppColors.lavender,
      ),
    );
  }
}
