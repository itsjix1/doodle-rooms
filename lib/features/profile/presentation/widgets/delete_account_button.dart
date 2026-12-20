import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../../auth/domain/auth_validators.dart';
import '../../../auth/presentation/auth_messages.dart';
import '../../../auth/presentation/widgets/form_error_banner.dart';
import '../../application/account_deletion.dart';

/// Deletes the account after two steps: a dialog explaining what is deleted
/// and what stays, then typing the username. Ends on the home screen as a
/// guest.
class DeleteAccountButton extends ConsumerStatefulWidget {
  const DeleteAccountButton({super.key});

  @override
  ConsumerState<DeleteAccountButton> createState() =>
      _DeleteAccountButtonState();
}

class _DeleteAccountButtonState extends ConsumerState<DeleteAccountButton> {
  bool _busy = false;

  Future<void> _start() async {
    // This button goes away with the account: keep what is needed after.
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);

    setState(() => _busy = true);
    try {
      final understood = await showDialog<bool>(
        context: context,
        builder: (_) => const _ExplainDialog(),
      );
      if (understood != true || !mounted) return;

      final String username;
      try {
        username = await _username();
      } catch (error) {
        _show(messenger, l10n.authFailureMessage(failureOf(error)));
        return;
      }
      if (!mounted) return;

      final deleted = await showDialog<bool>(
        context: context,
        builder: (_) => _ConfirmDialog(username: username),
      );
      if (deleted != true) return;

      router.go(AppRoutes.home);
      _show(messenger, l10n.deleteAccountDone);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The loaded profile's username. When the profile is not there (it
  /// failed to load and is being retried), asks once instead of waiting.
  Future<String> _username() async {
    final loaded = ref.read(currentProfileProvider).value;
    if (loaded != null) return loaded.username;
    final userId = ref.read(authUserIdProvider);
    final profile = userId == null
        ? null
        : await ref.read(authRepositoryProvider).fetchProfile(userId);
    if (profile == null) {
      throw const AuthFailureException(AuthFailure.notSignedIn);
    }
    return profile.username;
  }

  static void _show(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(foregroundColor: AppColors.error),
      onPressed: _busy ? null : _start,
      child: Text(AppLocalizations.of(context).deleteAccount),
    );
  }
}

final _destructiveStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.error,
  foregroundColor: AppColors.white,
);

/// Step 1: what is deleted and what stays. Pops true to go on.
class _ExplainDialog extends StatelessWidget {
  const _ExplainDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AlertDialog(
      backgroundColor: AppColors.background,
      scrollable: true,
      title: Text(l10n.deleteAccount),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.deleteAccountIntro),
          const SizedBox(height: 16),
          _Section(
            title: l10n.deleteAccountGoneTitle,
            icon: Icons.close_rounded,
            color: AppColors.error,
            items: [
              l10n.deleteAccountGoneAccount,
              l10n.deleteAccountGoneBoards,
              l10n.deleteAccountGonePhotos,
              l10n.deleteAccountGonePosts,
              l10n.deleteAccountGoneDrafts,
            ],
          ),
          const SizedBox(height: 16),
          _Section(
            title: l10n.deleteAccountStaysTitle,
            icon: Icons.check_rounded,
            color: AppColors.teal,
            items: [
              l10n.deleteAccountStaysBoards,
              l10n.deleteAccountStaysStrokes,
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.ink),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: _destructiveStyle,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.deleteAccountContinue),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: textTheme.titleSmall),
        ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 8),
                Expanded(child: Text(item, style: textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Step 2: the user types [username], then the account is deleted while the
/// dialog stays open. Pops true once it is gone; an error is shown here so
/// the user can try again.
class _ConfirmDialog extends ConsumerStatefulWidget {
  const _ConfirmDialog({required this.username});

  final String username;

  @override
  ConsumerState<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends ConsumerState<_ConfirmDialog> {
  final _controller = TextEditingController();
  bool _deleting = false;
  String? _error;

  bool get _matches => normalizeUsername(_controller.text) == widget.username;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting || !_matches) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(accountDeletionProvider).deleteAccount();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _error = l10n.authFailureMessage(failureOf(error));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final error = _error;

    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        backgroundColor: AppColors.background,
        scrollable: true,
        title: Text(l10n.deleteAccountConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              FormErrorBanner(message: error),
              const SizedBox(height: 12),
            ],
            Text(l10n.deleteAccountConfirmMessage),
            const SizedBox(height: 8),
            Text(
              widget.username,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              enabled: !_deleting,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l10n.usernameLabel),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _delete(),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.ink),
            onPressed: _deleting
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: _destructiveStyle,
            onPressed: _deleting || !_matches ? null : _delete,
            child: _deleting
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: l10n.deleteAccountInProgress,
                    ),
                  )
                : Text(l10n.deleteAccountConfirmButton),
          ),
        ],
      ),
    );
  }
}
