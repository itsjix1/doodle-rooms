import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Centered icon, title and message for screens that are not built yet.
class PlaceholderView extends StatelessWidget {
  const PlaceholderView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.accentColor = AppColors.lavender,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color accentColor;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 44, color: AppColors.ink),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
              textAlign: TextAlign.center,
            ),
            if (footer != null) ...[const SizedBox(height: 32), footer!],
          ],
        ),
      ),
    );
  }
}
