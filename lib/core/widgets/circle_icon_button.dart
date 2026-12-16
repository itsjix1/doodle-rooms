import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Round icon-only button with a required semantic label.
///
/// Never smaller than [kMinTouchTarget]. Set [showBadge] to draw a small
/// dot in the top corner (for example, unread notifications).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = kMinTouchTarget,
    this.iconSize = 24,
    this.backgroundColor = AppColors.surface,
    this.foregroundColor = AppColors.ink,
    this.showBadge = false,
    this.badgeColor = AppColors.pink,
  }) : assert(size >= kMinTouchTarget);

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool showBadge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      child: SizedBox.square(
        dimension: size,
        child: Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ExcludeSemantics(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: iconSize, color: foregroundColor),
                  if (showBadge)
                    PositionedDirectional(
                      top: size * 0.24,
                      end: size * 0.26,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: backgroundColor,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
