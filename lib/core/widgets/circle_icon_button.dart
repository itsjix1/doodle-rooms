import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';

/// Round icon-only button with a required semantic label.
///
/// Never smaller than [kMinTouchTarget]. Set [badgeCount] to show a
/// number in the top corner (for example, unread notifications).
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
    this.badgeCount = 0,
    this.badgeColor = AppColors.pink,
  }) : assert(size >= kMinTouchTarget);

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color backgroundColor;
  final Color foregroundColor;

  /// Nothing is shown for 0. The [semanticLabel] has to say it too.
  final int badgeCount;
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
                  if (badgeCount > 0)
                    PositionedDirectional(
                      top: size * 0.1,
                      end: size * 0.1,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: AppRadius.pillAll,
                        ),
                        child: Text(
                          badgeCount > 9 ? '9+' : '$badgeCount',
                          textDirection: TextDirection.ltr,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 11,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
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
