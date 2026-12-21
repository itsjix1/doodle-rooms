import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../../auth/presentation/widgets/username_field.dart';
import 'account_form.dart';

/// Changes the display name, whenever the user likes.
class ChangeDisplayNameScreen extends ConsumerStatefulWidget {
  const ChangeDisplayNameScreen({super.key});

  @override
  ConsumerState<ChangeDisplayNameScreen> createState() =>
      _ChangeDisplayNameScreenState();
}

class _ChangeDisplayNameScreenState
    extends ConsumerState<ChangeDisplayNameScreen>
    with AccountForm {
  late final _controller = TextEditingController(
    text: ref.read(currentProfileProvider).value?.displayName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await submit(
      () =>
          ref.read(authRepositoryProvider).updateDisplayName(_controller.text),
    );
    if (!saved || !mounted) return;
    ref.invalidate(currentProfileProvider);
    leave(AppLocalizations.of(context).accountSaved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthScaffold(
      title: l10n.displayNameTitle,
      subtitle: l10n.displayNameMessage,
      children: [
        Form(
          key: formKey,
          autovalidateMode: autovalidateMode,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            inputFormatters: [
              LengthLimitingTextInputFormatter(kDisplayNameMaxLength + 5),
            ],
            validator: (value) =>
                l10n.displayNameErrorText(validateDisplayName(value ?? '')),
            onFieldSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: l10n.displayNameLabel,
              helperText: l10n.displayNameHelper,
            ),
          ),
        ),
        const SizedBox(height: 24),
        ?errorBanner(l10n),
        LoadingButton(label: l10n.accountSave, loading: busy, onPressed: _save),
      ],
    );
  }
}

/// Changes the username, once in [kUsernameCooldown]. The server enforces
/// that; here the user sees when the next change is allowed.
class ChangeUsernameScreen extends ConsumerStatefulWidget {
  const ChangeUsernameScreen({super.key});

  @override
  ConsumerState<ChangeUsernameScreen> createState() =>
      _ChangeUsernameScreenState();
}

class _ChangeUsernameScreenState extends ConsumerState<ChangeUsernameScreen>
    with AccountForm {
  final _fieldKey = GlobalKey<UsernameFieldState>();
  late final String _current =
      ref.read(currentProfileProvider).value?.username ?? '';
  late final _controller = TextEditingController(text: _current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await submit(
      () => ref.read(authRepositoryProvider).changeUsername(_controller.text),
    );
    if (!mounted) return;
    if (saved) {
      ref
        ..invalidate(currentProfileProvider)
        ..invalidate(accountProvider);
      leave(AppLocalizations.of(context).accountSaved);
      return;
    }
    switch (failure) {
      case AuthFailure.usernameTaken:
        setState(() => failure = null);
        _fieldKey.currentState?.markTaken();
      case AuthFailure.usernameCooldown:
        // Changed on another device: show until when.
        ref.invalidate(accountProvider);
      case _:
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final next = ref
        .watch(accountProvider)
        .value
        ?.nextUsernameChange(clock.now());
    return AuthScaffold(
      title: l10n.usernameTitle,
      subtitle: l10n.usernameMessage,
      children: [
        Form(
          key: formKey,
          autovalidateMode: autovalidateMode,
          child: UsernameField(
            key: _fieldKey,
            controller: _controller,
            current: _current,
            enabled: next == null,
          ),
        ),
        const SizedBox(height: 24),
        if (next != null)
          _WaitNote(
            text: l10n.usernameNextChange(
              MaterialLocalizations.of(context).formatShortDate(next),
            ),
          )
        else
          ?errorBanner(l10n),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => LoadingButton(
            label: l10n.accountSave,
            loading: busy,
            onPressed:
                next != null || normalizeUsername(_controller.text) == _current
                ? null
                : _save,
          ),
        ),
      ],
    );
  }
}

class _WaitNote extends StatelessWidget {
  const _WaitNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        const ExcludeSemantics(
          child: Icon(Icons.schedule_rounded, color: AppColors.mutedText),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    ),
  );
}
