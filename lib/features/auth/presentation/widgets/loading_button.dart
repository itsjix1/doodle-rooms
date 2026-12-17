import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Full-width filled button that shows a spinner and ignores taps while
/// [loading] is true.
class LoadingButton extends StatelessWidget {
  const LoadingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          disabledBackgroundColor: loading
              ? AppColors.ink
              : AppColors.ink.withValues(alpha: 0.38),
          disabledForegroundColor: AppColors.white,
        ),
        child: loading
            ? Semantics(
                label: label,
                child: const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.white,
                  ),
                ),
              )
            : Text(label),
      ),
    );
  }
}
