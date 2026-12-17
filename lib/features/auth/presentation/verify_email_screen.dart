import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import 'auth_messages.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/email_line.dart';
import 'widgets/form_error_banner.dart';
import 'widgets/loading_button.dart';
import 'widgets/otp_code_field.dart';
import 'widgets/resend_code_button.dart';

/// Confirms a new account with the 6-digit code sent by email.
///
/// On success the user is signed in and the router leaves this screen.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  bool _verifying = false;
  AuthFailure? _failure;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_verifying) return;
    setState(() => _failure = null);
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() => _verifying = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .verifySignUpCode(email: widget.email, code: _codeController.text);
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = failureOf(error));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<bool> _resend() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _failure = null);
    try {
      await ref.read(authRepositoryProvider).resendSignUpCode(widget.email);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.codeResent)));
      return true;
    } catch (error) {
      if (mounted) setState(() => _failure = failureOf(error));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AuthScaffold(
      title: l10n.verifyEmailTitle,
      subtitle: l10n.verifyEmailMessage,
      children: [
        EmailLine(email: widget.email),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: OtpCodeField(
            controller: _codeController,
            onCompleted: (_) => _verify(),
          ),
        ),
        const SizedBox(height: 24),
        if (_failure != null) ...[
          FormErrorBanner(message: l10n.authFailureMessage(_failure!)),
          const SizedBox(height: 16),
        ],
        LoadingButton(
          label: l10n.verifyButton,
          loading: _verifying,
          onPressed: _verify,
        ),
        const SizedBox(height: 8),
        ResendCodeButton(onResend: _resend),
      ],
    );
  }
}
