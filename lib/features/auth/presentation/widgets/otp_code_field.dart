import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/auth_validators.dart';
import '../auth_messages.dart';

/// Single input for a 6-digit email code.
///
/// Accepts Arabic-Indic digits and converts them, always lays out left to
/// right, and calls [onCompleted] once all digits are entered.
class OtpCodeField extends StatelessWidget {
  const OtpCodeField({
    super.key,
    required this.controller,
    this.onCompleted,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.headlineSmall?.copyWith(
      letterSpacing: 12,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      style: style,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: const [DigitsOnlyFormatter(maxLength: kOtpLength)],
      validator: (value) => l10n.otpErrorText(validateOtp(value ?? '')),
      onChanged: (value) {
        if (value.length == kOtpLength) onCompleted?.call(value);
      },
      onFieldSubmitted: onCompleted,
      decoration: InputDecoration(
        labelText: l10n.codeFieldLabel,
        hintText: '000000',
        hintTextDirection: TextDirection.ltr,
      ),
    );
  }
}

/// Keeps only digits (converting Arabic-Indic ones) up to [maxLength].
class DigitsOnlyFormatter extends TextInputFormatter {
  const DigitsOnlyFormatter({required this.maxLength});

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = normalizeDigits(newValue.text);
    if (digits.length > maxLength) digits = digits.substring(0, maxLength);
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
