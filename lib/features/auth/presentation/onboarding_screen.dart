import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';
import 'auth_messages.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/birth_date_field.dart';
import 'widgets/form_error_banner.dart';
import 'widgets/loading_button.dart';
import 'widgets/username_field.dart';

/// Account completion for a user signed in without a profile (first Google
/// sign-in). The router keeps them here until the profile exists; the only
/// way out is signing out.
///
/// A user under the minimum age gets a friendly message while their
/// account is deleted, then is signed out and continues as a guest.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _UnderAgeStep { deleting, deleteFailed, deleted }

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameFieldKey = GlobalKey<UsernameFieldState>();

  late final TextEditingController _displayNameController;
  final _usernameController = TextEditingController();
  DateTime? _birthDate;

  bool _submitting = false;
  bool _submitted = false;
  bool _signingOut = false;
  AuthFailure? _failure;

  /// Non-null once the user turned out to be under the minimum age.
  _UnderAgeStep? _underAge;

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController(
      text: _prefilledDisplayName(
        ref.read(authRepositoryProvider).suggestedDisplayName,
      ),
    );
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  /// The Google name, cut to the allowed length.
  static String _prefilledDisplayName(String? name) {
    final trimmed = normalizeDisplayName(name ?? '');
    final runes = trimmed.runes;
    if (runes.length <= kDisplayNameMaxLength) return trimmed;
    return String.fromCharCodes(runes.take(kDisplayNameMaxLength)).trim();
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get _isUnderAge =>
      validateBirthDate(_birthDate, _today) == BirthDateError.tooYoung;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _failure = null;
    });
    // Checked before anything else: nothing is kept about an under-age
    // user, whatever else they entered.
    if (_isUnderAge) {
      await _startUnderAgeFlow();
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    final repository = ref.read(authRepositoryProvider);
    try {
      await repository.completeProfile(
        username: _usernameController.text,
        displayName: _displayNameController.text,
        birthDate: _birthDate!,
      );
      await _reloadProfile();
    } catch (error) {
      if (!mounted) return;
      final failure = failureOf(error);
      switch (failure) {
        case AuthFailure.tooYoung:
          await _startUnderAgeFlow();
        case AuthFailure.usernameTaken:
          setState(() => _submitting = false);
          _usernameFieldKey.currentState?.markTaken();
        case AuthFailure.profileAlreadyExists:
          // Completed elsewhere in the meantime: just move on.
          await _reloadProfile();
        case AuthFailure.notSignedIn:
          await _signOut();
        default:
          setState(() {
            _submitting = false;
            _failure = failure;
          });
      }
    }
  }

  /// Fetches the profile again; once it exists the router leaves this
  /// screen for the saved return path.
  Future<void> _reloadProfile() async {
    ref.invalidate(currentProfileProvider);
    try {
      await ref.read(currentProfileProvider.future);
    } catch (_) {
      // The router keeps the user here and the fetch is retried.
    }
    if (mounted) setState(() => _submitting = false);
  }

  Future<void> _startUnderAgeFlow() async {
    setState(() => _submitting = false);
    await _deleteAccount();
  }

  Future<void> _deleteAccount() async {
    setState(() => _underAge = _UnderAgeStep.deleting);
    _UnderAgeStep step;
    try {
      await ref.read(authRepositoryProvider).deleteIncompleteAccount();
      step = _UnderAgeStep.deleted;
    } catch (error) {
      // An account that is already gone needs no deleting.
      step = failureOf(error) == AuthFailure.notSignedIn
          ? _UnderAgeStep.deleted
          : _UnderAgeStep.deleteFailed;
    }
    if (mounted) setState(() => _underAge = step);
  }

  /// Signs out of Supabase and Google. The router then shows home as a
  /// guest.
  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // The local session is cleared even when the request fails.
    }
    if (mounted) setState(() => _signingOut = false);
  }

  @override
  Widget build(BuildContext context) {
    final underAge = _underAge;
    return underAge == null ? _buildForm(context) : _buildUnderAge(underAge);
  }

  Widget _buildForm(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = _submitting || _signingOut;

    return AuthScaffold(
      title: l10n.onboardingTitle,
      subtitle: l10n.onboardingSubtitle,
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.ink),
          onPressed: busy ? null : _signOut,
          child: Text(l10n.signOut),
        ),
      ],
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
                  enabled: !busy,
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
                  enabled: !busy,
                ),
                const SizedBox(height: 16),
                BirthDateField(
                  value: _birthDate,
                  enabled: !busy,
                  onChanged: (date) => setState(() => _birthDate = date),
                  // Being under age is handled on submit, not as a field
                  // error.
                  validator: (date) {
                    final error = validateBirthDate(date, _today);
                    return error == BirthDateError.tooYoung
                        ? null
                        : l10n.birthDateErrorText(error);
                  },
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
          label: l10n.onboardingSubmit,
          loading: _submitting,
          onPressed: _signingOut ? null : _submit,
        ),
      ],
    );
  }

  Widget _buildUnderAge(_UnderAgeStep step) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return AuthScaffold(
      title: l10n.underAgeTitle,
      children: [
        ExcludeSemantics(
          child: Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: AppColors.mustard,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.cake_rounded,
                size: 42,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          l10n.underAgeMessage(kMinimumAge),
          style: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
        ),
        const SizedBox(height: 32),
        if (step == _UnderAgeStep.deleteFailed) ...[
          FormErrorBanner(message: l10n.underAgeDeleteFailed),
          const SizedBox(height: 16),
          LoadingButton(label: l10n.retry, onPressed: _deleteAccount),
        ] else
          LoadingButton(
            label: step == _UnderAgeStep.deleting
                ? l10n.underAgeDeleting
                : l10n.underAgeDone,
            loading: step == _UnderAgeStep.deleting || _signingOut,
            onPressed: _signOut,
          ),
      ],
    );
  }
}
