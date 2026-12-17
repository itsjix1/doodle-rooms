import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import 'auth_messages.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/birth_date_field.dart';
import 'widgets/form_error_banner.dart';
import 'widgets/google_sign_in_button.dart';
import 'widgets/loading_button.dart';
import 'widgets/password_field.dart';
import 'widgets/username_field.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameFieldKey = GlobalKey<UsernameFieldState>();

  final _displayNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  DateTime? _birthDate;

  bool _submitting = false;
  bool _googleBusy = false;
  bool _submitted = false;
  AuthFailure? _failure;

  bool get _busy => _submitting || _googleBusy;

  @override
  void dispose() {
    _displayNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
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
        if (failure != AuthFailure.usernameTaken) _failure = failure;
      });
      if (failure == AuthFailure.usernameTaken) {
        _usernameFieldKey.currentState?.markTaken();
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
        ContinueWithGoogleButton(
          enabled: !_submitting,
          onStart: () => setState(() => _failure = null),
          onBusyChanged: (busy) => setState(() => _googleBusy = busy),
          onFailure: (failure) => setState(() => _failure = failure),
        ),
        const SizedBox(height: 20),
        const OrDivider(),
        const SizedBox(height: 20),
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
                UsernameField(
                  key: _usernameFieldKey,
                  controller: _usernameController,
                ),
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
                BirthDateField(
                  value: _birthDate,
                  onChanged: (date) => setState(() => _birthDate = date),
                  validator: (date) =>
                      l10n.birthDateErrorText(validateBirthDate(date, _today)),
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
          onPressed: _googleBusy ? null : _submit,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.haveAccountPrompt),
            TextButton(
              onPressed: _busy ? null : () => context.go(AppRoutes.signIn),
              child: Text(l10n.welcomeSignIn),
            ),
          ],
        ),
      ],
    );
  }
}
