import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/account.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../auth/presentation/widgets/email_line.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../../auth/presentation/widgets/otp_code_field.dart';
import '../../auth/presentation/widgets/resend_code_button.dart';
import 'account_form.dart';
import 'widgets/email_account_only.dart';

/// Changes the email. The server sends a code to the old and to the new
/// address and changes it once both are confirmed, like the code that
/// confirms a new account.
class ChangeEmailScreen extends ConsumerStatefulWidget {
  const ChangeEmailScreen({super.key});

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen>
    with AccountForm {
  final _email = TextEditingController();
  final _currentCode = TextEditingController();
  final _newCode = TextEditingController();

  /// Addresses whose code was accepted here. The server does not tell which
  /// one was confirmed earlier.
  final Set<String> _confirmed = {};

  /// The user wants another address than the one that is waiting.
  bool _startOver = false;

  @override
  void dispose() {
    _email.dispose();
    _currentCode.dispose();
    _newCode.dispose();
    super.dispose();
  }

  @override
  String failureText(AppLocalizations l10n, AuthFailure failure) =>
      failure == AuthFailure.emailAlreadyRegistered
      ? l10n.errorEmailInUse
      : super.failureText(l10n, failure);

  /// New codes are on their way: the old ones and what they confirmed are
  /// void.
  void _forgetCodes() {
    _currentCode.clear();
    _newCode.clear();
    _confirmed.clear();
  }

  Future<void> _request() async {
    final sent = await submit(
      () => ref.read(authRepositoryProvider).requestEmailChange(_email.text),
    );
    if (!sent || !mounted) return;
    ref.invalidate(accountProvider);
    // Stays busy until the address that is waiting is known.
    await run(() => ref.read(accountProvider.future));
    if (!mounted) return;
    setState(() {
      _startOver = false;
      submitted = false;
      _forgetCodes();
    });
  }

  Future<bool> _resend(Account account) async {
    final sent = await run(
      () => ref
          .read(authRepositoryProvider)
          .resendEmailChangeCodes(account.email),
    );
    if (!sent || !mounted) return sent;
    setState(_forgetCodes);
    showMessage(AppLocalizations.of(context).codeResent);
    return true;
  }

  Future<void> _confirm(String address, TextEditingController code) async {
    if (busy || validateOtp(code.text) != null) return;
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    var changed = false;
    final accepted = await run(() async {
      changed = await ref
          .read(authRepositoryProvider)
          .confirmEmailChange(address: address, code: code.text);
    });
    if (!accepted || !mounted) return;
    if (changed) {
      ref.invalidate(accountProvider);
      leave(l10n.changeEmailDone);
      return;
    }
    setState(() => _confirmed.add(address));
    showMessage(l10n.changeEmailOther);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthScaffold(
      title: l10n.changeEmailTitle,
      subtitle: l10n.changeEmailMessage,
      children: [
        EmailAccountOnly(
          builder: (context, account) {
            final pending = _startOver ? null : account.pendingEmail;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: pending == null
                  ? _newAddress(l10n, account)
                  : _codes(l10n, account, pending),
            );
          },
        ),
      ],
    );
  }

  List<Widget> _newAddress(AppLocalizations l10n, Account account) => [
    Text(
      l10n.changeEmailCurrent,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.mutedText),
    ),
    EmailLine(email: account.email),
    const SizedBox(height: 20),
    Form(
      key: formKey,
      autovalidateMode: autovalidateMode,
      child: TextFormField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        validator: (value) {
          final error = l10n.emailErrorText(validateEmail(value ?? ''));
          if (error != null) return error;
          return normalizeEmail(value!) == normalizeEmail(account.email)
              ? l10n.errorEmailSame
              : null;
        },
        onFieldSubmitted: (_) => _request(),
        decoration: InputDecoration(labelText: l10n.changeEmailNew),
      ),
    ),
    const SizedBox(height: 24),
    ?errorBanner(l10n),
    LoadingButton(
      label: l10n.changeEmailSend,
      loading: busy,
      onPressed: _request,
    ),
  ];

  List<Widget> _codes(AppLocalizations l10n, Account account, String pending) {
    final textTheme = Theme.of(context).textTheme;
    return [
      Text(
        l10n.changeEmailPending,
        style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
      ),
      EmailLine(email: pending),
      const SizedBox(height: 16),
      Text(l10n.changeEmailCodesMessage, style: textTheme.bodyMedium),
      const SizedBox(height: 20),
      for (final (address, code) in [
        (account.email, _currentCode),
        (pending, _newCode),
      ]) ...[
        _CodeEntry(
          key: ValueKey('code-$address'),
          address: address,
          controller: code,
          confirmed: _confirmed.contains(address),
          busy: busy,
          onConfirm: () => _confirm(address, code),
        ),
        const SizedBox(height: 20),
      ],
      ?errorBanner(l10n),
      ResendCodeButton(onResend: () => _resend(account)),
      Center(
        child: TextButton(
          onPressed: busy
              ? null
              : () => setState(() {
                  _startOver = true;
                  failure = null;
                }),
          child: Text(l10n.changeEmailUseOther),
        ),
      ),
    ];
  }
}

/// The code that was sent to one of the two addresses.
class _CodeEntry extends StatelessWidget {
  const _CodeEntry({
    super.key,
    required this.address,
    required this.controller,
    required this.confirmed,
    required this.busy,
    required this.onConfirm,
  });

  final String address;
  final TextEditingController controller;
  final bool confirmed;
  final bool busy;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          // The address stays readable inside Arabic text.
          l10n.changeEmailCodeFor('\u2066$address\u2069'),
          style: textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (confirmed)
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.teal),
                const SizedBox(width: 8),
                Text(l10n.changeEmailConfirmed, style: textTheme.bodyLarge),
              ],
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: OtpCodeField(
                  controller: controller,
                  autofocus: false,
                  onCompleted: (_) => onConfirm(),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => FilledButton(
                    onPressed: busy || validateOtp(controller.text) != null
                        ? null
                        : onConfirm,
                    child: Text(l10n.verifyButton),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
