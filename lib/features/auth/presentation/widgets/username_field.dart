import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/auth_providers.dart';
import '../../domain/auth_validators.dart';
import '../auth_messages.dart';

enum _UsernameStatus { idle, checking, available, taken, checkFailed }

/// Username input that checks availability while the user types.
///
/// Lowercases input and drops spaces. Validates the format, and reports a
/// username already known to be taken. Call [UsernameFieldState.markTaken]
/// through a `GlobalKey<UsernameFieldState>` when the server rejects it.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.current,
  });

  /// Wait after the last keystroke before checking a username.
  static const Duration debounce = Duration(milliseconds: 500);

  final TextEditingController controller;
  final bool enabled;

  /// The username the user has already, which is not checked: the server
  /// would call it taken.
  final String? current;

  @override
  ConsumerState<UsernameField> createState() => UsernameFieldState();
}

class UsernameFieldState extends ConsumerState<UsernameField> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();

  _UsernameStatus _status = _UsernameStatus.idle;
  Timer? _debounce;
  int _checkId = 0;

  @override
  void initState() {
    super.initState();
    // A prefilled username is checked right away.
    if (widget.controller.text.isNotEmpty) {
      _onChanged(widget.controller.text);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Shows the "taken" error, for a username the server just rejected.
  void markTaken() {
    _debounce?.cancel();
    _checkId++;
    setState(() => _status = _UsernameStatus.taken);
    _fieldKey.currentState?.validate();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final checkId = ++_checkId;
    final username = normalizeUsername(value);

    if (validateUsername(username) != null || username == widget.current) {
      setState(() => _status = _UsernameStatus.idle);
      return;
    }

    setState(() => _status = _UsernameStatus.checking);
    _debounce = Timer(UsernameField.debounce, () async {
      _UsernameStatus status;
      try {
        final available = await ref
            .read(authRepositoryProvider)
            .isUsernameAvailable(username);
        status = available ? _UsernameStatus.available : _UsernameStatus.taken;
      } catch (_) {
        status = _UsernameStatus.checkFailed;
      }
      if (!mounted || checkId != _checkId) return;
      setState(() => _status = status);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (
      String helper,
      Color? helperColor,
      Widget? suffix,
    ) = switch (_status) {
      _UsernameStatus.idle => (l10n.usernameHelper, null, null),
      _UsernameStatus.checking => (
        l10n.usernameChecking,
        null,
        const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      _UsernameStatus.available => (
        l10n.usernameAvailable,
        AppColors.teal,
        const Icon(Icons.check_circle_rounded, color: AppColors.teal),
      ),
      _UsernameStatus.taken => (l10n.usernameHelper, null, null),
      _UsernameStatus.checkFailed => (l10n.usernameCheckFailed, null, null),
    };

    return TextFormField(
      key: _fieldKey,
      controller: widget.controller,
      enabled: widget.enabled,
      textInputAction: TextInputAction.next,
      textDirection: TextDirection.ltr,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.newUsername],
      inputFormatters: [
        FilteringTextInputFormatter.deny(RegExp(r'\s')),
        LengthLimitingTextInputFormatter(kUsernameMaxLength),
        const _LowerCaseFormatter(),
      ],
      onChanged: _onChanged,
      validator: (value) {
        final formatError = l10n.usernameErrorText(
          validateUsername(normalizeUsername(value ?? '')),
        );
        if (formatError != null) return formatError;
        if (_status == _UsernameStatus.taken) return l10n.usernameTaken;
        return null;
      },
      decoration: InputDecoration(
        labelText: l10n.usernameLabel,
        helperText: helper,
        helperStyle: helperColor == null
            ? null
            : Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: helperColor),
        errorText: _status == _UsernameStatus.taken ? l10n.usernameTaken : null,
        suffixIcon: suffix == null
            ? null
            : Semantics(liveRegion: true, label: helper, child: suffix),
      ),
    );
  }
}

class _LowerCaseFormatter extends TextInputFormatter {
  const _LowerCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toLowerCase());
}
