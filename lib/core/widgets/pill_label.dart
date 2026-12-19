import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

/// Small rounded tag, e.g. "Start fresh".
class PillLabel extends StatelessWidget {
  const PillLabel({
    super.key,
    required this.text,
    this.icon,
    this.backgroundColor = AppColors.white,
    this.foregroundColor = AppColors.ink,
  });

  final String text;
  final IconData? icon;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: foregroundColor);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: foregroundColor),
              const SizedBox(width: 6),
            ],
            Flexible(child: Text(text, style: style)),
          ],
        ),
      ),
    );
  }
}
