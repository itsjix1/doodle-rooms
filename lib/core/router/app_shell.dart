import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/account_gate.dart';
import '../../l10n/app_localizations.dart';
import 'app_routes.dart';
import '../../features/progress/application/progress_providers.dart';
import '../widgets/floating_nav_bar.dart';

/// Scaffold shared by the bottom navigation tabs.
///
/// Home, community and profile are branches of the shell. "Create" is not:
/// it opens the create screen as a full-screen route on top, so the
/// selected tab stays the one the user came from.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Position of the create item in the bar.
  static const int _createItem = 2;

  static const int _profileBranch = 2;

  /// Shell branch of a bar item (the create item has none).
  static int _branchOf(int item) => item > _createItem ? item - 1 : item;

  /// Bar item of a shell branch.
  static int _itemOf(int branch) => branch >= _createItem ? branch + 1 : branch;

  void _onSelected(BuildContext context, int item) {
    if (item == _createItem) {
      requireAccount(
        context,
        () => context.push(AppRoutes.create),
        returnTo: AppRoutes.create,
      );
      return;
    }
    final branch = _branchOf(item);
    if (branch == _profileBranch) {
      // Reactions and the like may have come in since.
      ProviderScope.containerOf(context).invalidate(progressProvider);
    }
    navigationShell.goBranch(
      branch,
      initialLocation: branch == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      extendBody: true,
      body: ShellScrollPadding(
        bottom: FloatingNavBar.scrollPaddingFor(
          MediaQuery.paddingOf(context).bottom,
        ),
        child: navigationShell,
      ),
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: _itemOf(navigationShell.currentIndex),
        onSelected: (index) => _onSelected(context, index),
        items: [
          FloatingNavBarItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: l10n.navHome,
          ),
          FloatingNavBarItem(
            icon: Icons.groups_outlined,
            selectedIcon: Icons.groups_rounded,
            label: l10n.navCommunity,
          ),
          FloatingNavBarItem(
            icon: Icons.add_circle_outline_rounded,
            selectedIcon: Icons.add_circle_rounded,
            label: l10n.navCreate,
          ),
          FloatingNavBarItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: l10n.navProfile,
          ),
        ],
      ),
    );
  }
}
