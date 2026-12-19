import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/board_code.dart';

/// Big single-line input for a board code.
///
/// Uppercases as you type, ignores spaces, dashes and other separators,
/// converts Arabic-Indic digits, keeps at most 8 characters and picks the
/// code out of a pasted invitation message.
class BoardCodeField extends StatelessWidget {
  const BoardCodeField({
    super.key,
    required this.controller,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.headlineMedium?.copyWith(
      letterSpacing: 6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return TextField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      style: style,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.go,
      inputFormatters: const [BoardCodeFormatter()],
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: l10n.joinCodeFieldLabel,
        helperText: l10n.joinCodeHelper,
        hintText: 'ABCD2345',
        hintTextDirection: TextDirection.ltr,
        hintStyle: style?.copyWith(color: AppColors.outline),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 20,
        ),
      ),
    );
  }
}

/// Applies [normalizeBoardCode] to every edit and keeps the cursor at the
/// end, where the next character goes.
class BoardCodeFormatter extends TextInputFormatter {
  const BoardCodeFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final code = normalizeBoardCode(newValue.text);
    if (code == newValue.text) return newValue;
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }
}
