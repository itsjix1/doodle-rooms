import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/account.dart';
import '../../auth/domain/profile.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../profile/presentation/widgets/language_switch.dart';

/// Everything the user can change about their account, each on its own
/// screen, and their date of birth to look at.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).value;
    final account = ref.watch(accountProvider);

    return TaskScaffold(
      title: l10n.accountTitle,
      body: profile == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Picture(profile: profile),
                      const SizedBox(height: 24),
                      _Card(
                        children: [
                          _Row(
                            label: l10n.displayNameTitle,
                            value: profile.displayName,
                            route: AppRoutes.accountName,
                          ),
                          _Row(
                            label: l10n.usernameTitle,
                            value: '@${profile.username}',
                            ltr: true,
                            note: _usernameNote(context, account.value),
                            route: AppRoutes.accountUsername,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _Card(children: [_Discoverable(profile: profile)]),
                      const SizedBox(height: 16),
                      switch (account) {
                        AsyncValue(:final value?) => _Private(account: value),
                        AsyncValue(hasError: true, isLoading: false) =>
                          _LoadFailed(
                            onRetry: () => ref.invalidate(accountProvider),
                          ),
                        _ => const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      },
                      const SizedBox(height: 28),
                      const LanguageSwitch(),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  static String? _usernameNote(BuildContext context, Account? account) {
    final next = account?.nextUsernameChange(clock.now());
    if (next == null) return null;
    return AppLocalizations.of(context).usernameNextChange(
      MaterialLocalizations.of(context).formatShortDate(next),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void open() => context.push(AppRoutes.avatar);
    return Column(
      children: [
        // Frames reach 23 beyond the avatar.
        const SizedBox(height: 18),
        Semantics(
          image: true,
          label: l10n.profileAvatarLabel(profile.displayName),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: open,
            child: AvatarView(
              avatar: profile.avatar,
              color: profile.avatarColor,
              name: profile.displayName,
              size: 104,
              frame: profile.frame,
              border: Border.all(color: AppColors.surface, width: 3),
            ),
          ),
        ),
        const SizedBox(height: 24),
        TextButton(onPressed: open, child: Text(l10n.accountChangePicture)),
      ],
    );
  }
}

/// Whether others find the user by searching their name. Off until they said
/// yes, here or on the friends screen.
class _Discoverable extends ConsumerStatefulWidget {
  const _Discoverable({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_Discoverable> createState() => _DiscoverableState();
}

class _DiscoverableState extends ConsumerState<_Discoverable> {
  /// What is being saved.
  bool? _saving;

  Future<void> _change(bool value) async {
    setState(() => _saving = value);
    try {
      await ref.read(authRepositoryProvider).setDiscoverable(value);
      ref.invalidate(currentProfileProvider);
      await ref.read(currentProfileProvider.future);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).authFailureMessage(failureOf(error)),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SwitchListTile(
      title: Text(l10n.discoverableTitle),
      subtitle: Text(
        l10n.discoverableNote,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.mutedText),
      ),
      value: _saving ?? widget.profile.discoverable ?? false,
      onChanged: _saving == null ? _change : null,
    );
  }
}

/// How the user signs in, and their date of birth.
class _Private extends StatelessWidget {
  const _Private({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pending = account.pendingEmail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (account.hasPassword)
          _Card(
            children: [
              _Row(
                label: l10n.emailLabel,
                value: account.email,
                ltr: true,
                note: pending == null
                    ? null
                    // The address stays readable inside Arabic text.
                    : l10n.accountEmailPending('\u2066$pending\u2069'),
                route: AppRoutes.accountEmail,
              ),
              _Row(
                label: l10n.passwordLabel,
                value: '••••••••',
                ltr: true,
                hideValue: true,
                route: AppRoutes.accountPassword,
              ),
            ],
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              l10n.accountManagedByGoogle,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.mutedText),
            ),
          ),
        const SizedBox(height: 16),
        _Card(
          children: [
            _Row(
              label: l10n.birthDateLabel,
              value: MaterialLocalizations.of(context)
                  .formatShortDate(account.birthDate),
              note: l10n.accountBirthDateNote,
            ),
          ],
        ),
      ],
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Text(l10n.accountLoadFailed, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onRetry, child: Text(l10n.retry)),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: AppRadius.mdAll,
      side: BorderSide(color: AppColors.outline),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const Divider(height: 1, color: AppColors.outline),
          child,
        ],
      ],
    ),
  );
}

/// One thing about the account; opens [route] when it can be changed.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.note,
    this.route,
    this.ltr = false,
    this.hideValue = false,
  });

  final String label;
  final String value;
  final String? note;
  final String? route;

  /// For emails and usernames, inside Arabic too.
  final bool ltr;

  /// The value says nothing to a screen reader.
  final bool hideValue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    final route = this.route;
    return ListTile(
      title: Text(label, style: muted),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            excluding: hideValue,
            child: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : null,
              style: textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (note case final note?) Text(note, style: muted),
        ],
      ),
      trailing: route == null ? null : const Icon(Icons.edit_rounded, size: 20),
      onTap: route == null ? null : () => context.push(route),
    );
  }
}
