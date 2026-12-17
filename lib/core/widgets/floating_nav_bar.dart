import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

class FloatingNavBarItem {
  const FloatingNavBarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Dark, pill-shaped bottom navigation bar that floats above the content.
///
/// The selected item expands into a pink pill with its label; the others
/// show only their icon but keep the label for screen readers.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  /// Vertical space content should leave free so it is not hidden behind
  /// the bar (bar height plus its outer margin).
  static const double reservedHeight = _barHeight + _bottomMargin + 16;

  static const double _barHeight = 68;
  static const double _bottomMargin = 12;

  final List<FloatingNavBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 0, 20, _bottomMargin),
      child: Container(
        height: _barHeight,
        padding: const EdgeInsets.all(8),
        decoration: const BoxDecoration(
          color: AppColors.ink,
          borderRadius: AppRadius.pillAll,
          boxShadow: [
            BoxShadow(
              color: Color(0x261E1E24),
              blurRadius: 28,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                flex: i == selectedIndex ? 2 : 1,
                child: _NavItem(
                  item: items[i],
                  selected: i == selectedIndex,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FloatingNavBarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600);

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: selected ? AppColors.pink : Colors.transparent,
                borderRadius: AppRadius.pillAll,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 24,
                    color: selected ? AppColors.ink : AppColors.onInkMuted,
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    // Shrinks a long label (large text settings, long
                    // translations) instead of cutting it off.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.label,
                          style: labelStyle,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
