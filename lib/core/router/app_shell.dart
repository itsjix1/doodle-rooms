import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/account_gate.dart';
import '../../l10n/app_localizations.dart';
import 'app_routes.dart';
import '../widgets/floating_nav_bar.dart';

/// Scaffold shared by the bottom navigation tabs.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const int _createIndex = 2;

  void _onSelected(BuildContext context, int index) {
    void open() => navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
    if (index == _createIndex) {
      requireAccount(context, open, returnTo: AppRoutes.create);
    } else {
      open();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: navigationShell.currentIndex,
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
