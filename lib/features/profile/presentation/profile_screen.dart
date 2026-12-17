import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/locale_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/auth_messages.dart';

/// Placeholder profile screen. Hosts the language switch and sign-out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: FloatingNavBar.reservedHeight),
        child: PlaceholderView(
          icon: Icons.person_rounded,
          title: l10n.profileScreenTitle,
          message: l10n.comingSoon,
          accentColor: AppColors.lavender,
          footer: const Column(
            children: [LanguageSwitch(), SizedBox(height: 32), SignOutButton()],
          ),
        ),
      ),
    );
  }
}

/// Lets the user pick Arabic or English.
class LanguageSwitch extends ConsumerWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeProvider);

    return Column(
      children: [
        Text(
          l10n.languageTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: AppLocales.arabic.languageCode,
              label: Text(l10n.languageArabic),
            ),
            ButtonSegment(
              value: AppLocales.english.languageCode,
              label: Text(l10n.languageEnglish),
            ),
          ],
          selected: {locale.languageCode},
          onSelectionChanged: (selection) => ref
              .read(localeProvider.notifier)
              .setLocale(Locale(selection.first)),
        ),
      ],
    );
  }
}

/// Signs the user out; the router then shows the welcome screen.
class SignOutButton extends ConsumerStatefulWidget {
  const SignOutButton({super.key});

  @override
  ConsumerState<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends ConsumerState<SignOutButton> {
  bool _loading = false;

  Future<void> _signOut() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.authFailureMessage(failureOf(error)))),
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return OutlinedButton.icon(
      onPressed: _loading ? null : _signOut,
      icon: _loading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.logout_rounded),
      label: Text(l10n.signOut),
    );
  }
}
