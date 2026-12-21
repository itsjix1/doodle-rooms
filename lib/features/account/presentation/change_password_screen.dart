import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../../auth/presentation/widgets/password_field.dart';
import 'account_form.dart';
import 'widgets/email_account_only.dart';

/// Changes the password, after asking for the current one.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen>
    with AccountForm {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await submit(
      () => ref
          .read(authRepositoryProvider)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _new.text,
          ),
    );
    if (!saved || !mounted) return;
    leave(AppLocalizations.of(context).passwordUpdated);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthScaffold(
      title: l10n.changePasswordTitle,
      subtitle: l10n.changePasswordMessage,
      children: [
        EmailAccountOnly(
          builder: (context, account) => AutofillGroup(
            child: Form(
              key: formKey,
              autovalidateMode: autovalidateMode,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PasswordField(
                    key: const ValueKey('current-password'),
                    controller: _current,
                    label: l10n.currentPasswordLabel,
                    // Whatever its length: the rules may have been others
                    // when it was chosen.
                    validator: (value) =>
                        (value ?? '').isEmpty ? l10n.errorPasswordEmpty : null,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    key: const ValueKey('new-password'),
                    controller: _new,
                    label: l10n.newPasswordLabel,
                    helperText: l10n.passwordHelper(kPasswordMinLength),
                    isNewPassword: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    key: const ValueKey('confirm-password'),
                    controller: _confirm,
                    label: l10n.confirmPasswordLabel,
                    isNewPassword: true,
                    validator: (value) => value != _new.text
                        ? l10n.errorPasswordsDontMatch
                        : null,
                    onFieldSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 24),
                  ?errorBanner(l10n),
                  LoadingButton(
                    label: l10n.savePasswordButton,
                    loading: busy,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
