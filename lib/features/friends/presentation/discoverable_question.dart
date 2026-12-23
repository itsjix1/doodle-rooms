import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Asks whether others may find this user by searching their name. Null when it
/// was closed without an answer.
Future<bool?> askDiscoverable(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (context) {
    final l10n = AppLocalizations.of(context);
    // Both answers look the same: neither is the better one.
    Widget answer(String label, {required bool value}) => Expanded(
      child: OutlinedButton(
        onPressed: () => Navigator.of(context).pop(value),
        child: Text(label),
      ),
    );
    return AlertDialog(
      backgroundColor: AppColors.background,
      scrollable: true,
      title: Text(l10n.discoverableQuestion),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.discoverableQuestionNote),
          const SizedBox(height: 24),
          Row(
            children: [
              answer(l10n.answerYes, value: true),
              const SizedBox(width: 12),
              answer(l10n.answerNo, value: false),
            ],
          ),
        ],
      ),
    );
  },
);
