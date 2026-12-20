import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Asks the user to confirm an action. Resolves to true only when they tap
/// [confirmLabel]; dismissing or cancelling gives false.
///
/// With [cancelByDefault] the focus starts on Cancel, so that Enter on a
/// keyboard does not confirm.
Future<bool> showConfirmDialog(
  BuildContext context, {
  String? title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
  bool cancelByDefault = false,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.background,
      title: title == null ? null : Text(title),
      content: Text(message),
      actions: [
        TextButton(
          autofocus: cancelByDefault,
          style: TextButton.styleFrom(foregroundColor: AppColors.ink),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: AppColors.white,
                )
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
