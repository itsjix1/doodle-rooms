import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import 'auth_messages.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/email_line.dart';
import 'widgets/form_error_banner.dart';
import 'widgets/loading_button.dart';
import 'widgets/otp_code_field.dart';
import 'widgets/password_field.dart';
import 'widgets/resend_code_button.dart';

enum _Step { email, code, newPassword }

/// Password reset in three steps on one route: email, 6-digit recovery
/// code, then a new password.
///
/// Verifying the code signs the user in. [passwordRecoveryProvider] keeps
/// the router from leaving this screen until the new password is saved.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  late final PasswordRecoveryNotifier _recovery;

  /// True while this screen holds the recovery flag.
  bool _recoveryActive = false;

  _Step _step = _Step.email;
  bool _loading = false;
  bool _submitted = false;
  AuthFailure? _failure;

  String get _email => normalizeEmail(_emailController.text);

  @override
  void initState() {
    super.initState();
    _recovery = ref.read(passwordRecoveryProvider.notifier);
  }

  @override
  void dispose() {
    // Leaving mid-recovery (for example with the back button): release the
    // flag so the router routes the signed-in user again. Deferred because
    // providers must not change while the widget tree is being finalized.
    if (_recoveryActive) Future.microtask(_recovery.finish);
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _goTo(_Step step) => setState(() {
    _step = step;
    _submitted = false;
    _failure = null;
  });

  /// Runs [action] with loading and error handling; returns true on success.
  Future<bool> _run(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _failure = null;
    });
    if (!_formKey.currentState!.validate()) return false;

    setState(() => _loading = true);
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) setState(() => _failure = failureOf(error));
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() async {
    final sent = await _run(
      () => ref.read(authRepositoryProvider).sendPasswordResetCode(_email),
    );
    if (sent && mounted) _goTo(_Step.code);
  }

  Future<void> _verifyCode() async {
    if (_loading) return;
    final verified = await _run(() async {
      _setRecovery(true);
      try {
        await ref
            .read(authRepositoryProvider)
            .verifyPasswordResetCode(email: _email, code: _codeController.text);
      } catch (_) {
        _setRecovery(false);
        rethrow;
      }
    });
    if (verified && mounted) _goTo(_Step.newPassword);
  }

  Future<bool> _resendCode() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _failure = null);
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetCode(_email);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.codeResent)));
      return true;
    } catch (error) {
      if (mounted) setState(() => _failure = failureOf(error));
      return false;
    }
  }

  Future<void> _savePassword() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saved = await _run(
      () => ref
          .read(authRepositoryProvider)
          .updatePassword(_passwordController.text),
    );
    if (!saved) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.passwordUpdated)));
    // The router now sends the signed-in user home.
    _setRecovery(false);
  }

  void _setRecovery(bool active) {
    _recoveryActive = active;
    active ? _recovery.start() : _recovery.finish();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final (String title, String subtitle) = switch (_step) {
      _Step.email => (
        l10n.forgotPasswordTitle,
        l10n.forgotPasswordEmailMessage,
      ),
      _Step.code => (l10n.forgotPasswordTitle, l10n.forgotPasswordCodeMessage),
      _Step.newPassword => (
        l10n.newPasswordTitle,
        l10n.passwordHelper(kPasswordMinLength),
      ),
    };

    return AuthScaffold(
      title: title,
      subtitle: subtitle,
      children: [
        Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: switch (_step) {
              _Step.email => _emailStep(l10n),
              _Step.code => _codeStep(l10n),
              _Step.newPassword => _newPasswordStep(l10n),
            },
          ),
        ),
      ],
    );
  }

  Widget? _errorBanner(AppLocalizations l10n) => _failure == null
      ? null
      : Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: FormErrorBanner(message: l10n.authFailureMessage(_failure!)),
        );

  List<Widget> _emailStep(AppLocalizations l10n) => [
    TextFormField(
      key: const ValueKey('reset-email'),
      controller: _emailController,
      autofocus: widget.initialEmail.isEmpty,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      textDirection: TextDirection.ltr,
      autocorrect: false,
      autofillHints: const [AutofillHints.email],
      validator: (value) => l10n.emailErrorText(validateEmail(value ?? '')),
      onFieldSubmitted: (_) => _sendCode(),
      decoration: InputDecoration(labelText: l10n.emailLabel),
    ),
    const SizedBox(height: 24),
    ?_errorBanner(l10n),
    LoadingButton(
      label: l10n.sendCodeButton,
      loading: _loading,
      onPressed: _sendCode,
    ),
  ];

  List<Widget> _codeStep(AppLocalizations l10n) => [
    EmailLine(email: _email),
    const SizedBox(height: 24),
    OtpCodeField(
      key: const ValueKey('reset-code'),
      controller: _codeController,
      onCompleted: (_) => _verifyCode(),
    ),
    const SizedBox(height: 24),
    ?_errorBanner(l10n),
    LoadingButton(
      label: l10n.verifyButton,
      loading: _loading,
      onPressed: _verifyCode,
    ),
    const SizedBox(height: 8),
    ResendCodeButton(onResend: _resendCode),
    Center(
      child: TextButton(
        onPressed: _loading
            ? null
            : () {
                _codeController.clear();
                _goTo(_Step.email);
              },
        child: Text(l10n.useDifferentEmail),
      ),
    ),
  ];

  List<Widget> _newPasswordStep(AppLocalizations l10n) => [
    PasswordField(
      key: const ValueKey('reset-password'),
      controller: _passwordController,
      label: l10n.newPasswordLabel,
      isNewPassword: true,
      textInputAction: TextInputAction.next,
    ),
    const SizedBox(height: 16),
    PasswordField(
      key: const ValueKey('reset-confirm'),
      controller: _confirmController,
      label: l10n.confirmPasswordLabel,
      isNewPassword: true,
      validator: (value) => value != _passwordController.text
          ? l10n.errorPasswordsDontMatch
          : null,
      onFieldSubmitted: (_) => _savePassword(),
    ),
    const SizedBox(height: 24),
    ?_errorBanner(l10n),
    LoadingButton(
      label: l10n.savePasswordButton,
      loading: _loading,
      onPressed: _savePassword,
    ),
  ];
}
