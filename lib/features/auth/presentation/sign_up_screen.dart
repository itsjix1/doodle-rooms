import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import 'auth_messages.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/form_error_banner.dart';
import 'widgets/loading_button.dart';
import 'widgets/password_field.dart';

enum _UsernameStatus { idle, checking, available, taken, checkFailed }

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  /// Wait after the last keystroke before checking a username.
  static const Duration usernameDebounce = Duration(milliseconds: 500);

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameFieldKey = GlobalKey<FormFieldState<String>>();
  final _birthDateFieldKey = GlobalKey<FormFieldState<String>>();

  final _displayNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _birthDateController = TextEditingController();

  DateTime? _birthDate;
  _UsernameStatus _usernameStatus = _UsernameStatus.idle;
  Timer? _usernameDebounce;
  int _usernameCheckId = 0;

  bool _submitting = false;
  bool _submitted = false;
  AuthFailure? _failure;

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _displayNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _onUsernameChanged(String value) {
    _usernameDebounce?.cancel();
    final checkId = ++_usernameCheckId;
    final username = normalizeUsername(value);

    if (validateUsername(username) != null) {
      setState(() => _usernameStatus = _UsernameStatus.idle);
      return;
    }

    setState(() => _usernameStatus = _UsernameStatus.checking);
    _usernameDebounce = Timer(SignUpScreen.usernameDebounce, () async {
      _UsernameStatus status;
      try {
        final available = await ref
            .read(authRepositoryProvider)
            .isUsernameAvailable(username);
        status = available ? _UsernameStatus.available : _UsernameStatus.taken;
      } catch (_) {
        status = _UsernameStatus.checkFailed;
      }
      if (!mounted || checkId != _usernameCheckId) return;
      setState(() => _usernameStatus = status);
    });
  }

  Future<void> _pickBirthDate() async {
    FocusScope.of(context).unfocus();
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(today.year - kMinimumAge - 5, 1, 1),
      firstDate: DateTime(1900),
      lastDate: today,
      initialDatePickerMode: DatePickerMode.year,
      helpText: AppLocalizations.of(context).birthDateLabel,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _birthDate = picked;
      _birthDateController.text = MaterialLocalizations.of(context)
          .formatMediumDate(picked);
    });
    // Show the age message right away instead of waiting for submit.
    _birthDateFieldKey.currentState?.validate();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _failure = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    final email = normalizeEmail(_emailController.text);
    try {
      final needsVerification = await ref
          .read(authRepositoryProvider)
          .signUp(
            email: email,
            password: _passwordController.text,
            username: _usernameController.text,
            displayName: _displayNameController.text,
            birthDate: _birthDate!,
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      // When no verification is needed the router moves on by itself.
      if (needsVerification) context.go(AppRoutes.verifyEmailFor(email));
    } catch (error) {
      if (!mounted) return;
      final failure = failureOf(error);
      setState(() {
        _submitting = false;
        if (failure == AuthFailure.usernameTaken) {
          _usernameStatus = _UsernameStatus.taken;
        } else {
          _failure = failure;
        }
      });
      if (failure == AuthFailure.usernameTaken) {
        _usernameFieldKey.currentState?.validate();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AuthScaffold(
      title: l10n.signUpTitle,
      subtitle: l10n.signUpSubtitle,
      children: [
        AutofillGroup(
          child: Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _displayNameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(kDisplayNameMaxLength + 5),
                  ],
                  validator: (value) => l10n.displayNameErrorText(
                    validateDisplayName(value ?? ''),
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.displayNameLabel,
                    helperText: l10n.displayNameHelper,
                  ),
                ),
                const SizedBox(height: 16),
                _buildUsernameField(l10n),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  validator: (value) =>
                      l10n.emailErrorText(validateEmail(value ?? '')),
                  decoration: InputDecoration(labelText: l10n.emailLabel),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _passwordController,
                  label: l10n.passwordLabel,
                  helperText: l10n.passwordHelper(kPasswordMinLength),
                  isNewPassword: true,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: _birthDateFieldKey,
                  controller: _birthDateController,
                  readOnly: true,
                  onTap: _pickBirthDate,
                  validator: (_) => l10n.birthDateErrorText(
                    validateBirthDate(_birthDate, _today),
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.birthDateLabel,
                    hintText: l10n.birthDateHint,
                    helperText: l10n.birthDateHelper,
                    suffixIcon: const Icon(Icons.calendar_today_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        if (_failure != null) ...[
          FormErrorBanner(message: l10n.authFailureMessage(_failure!)),
          const SizedBox(height: 16),
        ],
        LoadingButton(
          label: l10n.signUpSubmit,
          loading: _submitting,
          onPressed: _submit,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.haveAccountPrompt),
            TextButton(
              onPressed: _submitting
                  ? null
                  : () => context.go(AppRoutes.signIn),
              child: Text(l10n.welcomeSignIn),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildUsernameField(AppLocalizations l10n) {
    final (
      String helper,
      Color? helperColor,
      Widget? suffix,
    ) = switch (_usernameStatus) {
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
      key: _usernameFieldKey,
      controller: _usernameController,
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
      onChanged: _onUsernameChanged,
      validator: (value) {
        final formatError = l10n.usernameErrorText(
          validateUsername(normalizeUsername(value ?? '')),
        );
        if (formatError != null) return formatError;
        if (_usernameStatus == _UsernameStatus.taken) return l10n.usernameTaken;
        return null;
      },
      decoration: InputDecoration(
        labelText: l10n.usernameLabel,
        helperText: helper,
        helperStyle: helperColor == null
            ? null
            : Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: helperColor),
        errorText: _usernameStatus == _UsernameStatus.taken
            ? l10n.usernameTaken
            : null,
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
