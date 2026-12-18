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

  /// Height of the bar itself.
  static const double barHeight = 68;

  /// Gap between the bar and the bottom of the safe area (above the
  /// system gesture bar or navigation buttons).
  static const double bottomMargin = 12;

  /// Extra space between the last scrolled item and the top of the bar.
  static const double contentGap = 24;

  /// Bottom padding a scrollable screen behind the bar needs so its last
  /// item can scroll fully above it: the bar, its margin, the system
  /// bottom inset ([systemInset]) and [contentGap]. Screens read it with
  /// [ShellScrollPadding.of].
  static double scrollPaddingFor(double systemInset) =>
      barHeight + bottomMargin + systemInset + contentGap;

  final List<FloatingNavBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, bottomMargin),
        height: barHeight,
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

/// The bottom padding every scrollable screen inside the shell uses, given
/// by the shell (see [FloatingNavBar.scrollPaddingFor]).
///
/// The shell measures the system inset itself: inside its scaffold's body
/// the bottom padding is already replaced by the bar's height.
class ShellScrollPadding extends InheritedWidget {
  const ShellScrollPadding({
    super.key,
    required this.bottom,
    required super.child,
  });

  final double bottom;

  /// The padding for [context]'s screen; computed from its own insets
  /// outside the shell.
  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ShellScrollPadding>()
          ?.bottom ??
      FloatingNavBar.scrollPaddingFor(MediaQuery.paddingOf(context).bottom);

  @override
  bool updateShouldNotify(ShellScrollPadding oldWidget) =>
      bottom != oldWidget.bottom;
}
