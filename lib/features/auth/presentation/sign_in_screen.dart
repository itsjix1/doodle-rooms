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
import 'widgets/form_error_banner.dart';
import 'widgets/google_sign_in_button.dart';
import 'widgets/loading_button.dart';
import 'widgets/password_field.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _submitting = false;
  bool _googleBusy = false;
  bool _submitted = false;
  AuthFailure? _failure;

  bool get _busy => _submitting || _googleBusy;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _failure = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    final repository = ref.read(authRepositoryProvider);
    final email = normalizeEmail(_emailController.text);
    try {
      // On success the router sends the user home.
      await repository.signIn(email: email, password: _passwordController.text);
    } catch (error) {
      final failure = failureOf(error);
      if (failure == AuthFailure.emailNotConfirmed) {
        await _continueEmailVerification(email);
        return;
      }
      if (!mounted) return;
      setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// The account exists but its email was never confirmed: send a fresh
  /// code and open the verification screen.
  Future<void> _continueEmailVerification(String email) async {
    try {
      await ref.read(authRepositoryProvider).resendSignUpCode(email);
    } catch (_) {
      // The user can still ask for another code on the next screen.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).emailNotConfirmedCodeSent),
        ),
      );
    context.go(AppRoutes.verifyEmailFor(email));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AuthScaffold(
      title: l10n.signInTitle,
      subtitle: l10n.signInSubtitle,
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
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  autofillHints: const [
                    AutofillHints.email,
                    AutofillHints.username,
                  ],
                  validator: (value) =>
                      l10n.emailErrorText(validateEmail(value ?? '')),
                  decoration: InputDecoration(labelText: l10n.emailLabel),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _passwordController,
                  label: l10n.passwordLabel,
                  // Any non-empty password may be valid for older accounts.
                  validator: (value) =>
                      (value ?? '').isEmpty ? l10n.errorPasswordEmpty : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => context.go(
                    AppRoutes.forgotPasswordFor(
                      normalizeEmail(_emailController.text),
                    ),
                  ),
            child: Text(l10n.forgotPasswordLink),
          ),
        ),
        const SizedBox(height: 16),
        if (_failure != null) ...[
          FormErrorBanner(message: l10n.authFailureMessage(_failure!)),
          const SizedBox(height: 16),
        ],
        LoadingButton(
          label: l10n.signInSubmit,
          loading: _submitting,
          onPressed: _googleBusy ? null : _submit,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.noAccountPrompt),
            TextButton(
              onPressed: _busy ? null : () => context.go(AppRoutes.signUp),
              child: Text(l10n.welcomeCreateAccount),
            ),
          ],
        ),
      ],
    );
  }
}
