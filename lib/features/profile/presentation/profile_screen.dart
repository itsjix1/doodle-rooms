import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/locale_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../community/application/community_providers.dart';
import '../../scrapbook/application/scrapbook_providers.dart';
import 'widgets/delete_account_button.dart';
import 'widgets/finished_boards_section.dart';

/// Profile: the user's finished boards, the language switch, sign-out and
/// account deletion; for guests, a card inviting them to create an account or sign in.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    if (!ref.watch(isSignedInProvider)) {
      return SafeArea(
        bottom: false,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              ShellScrollPadding.of(context),
            ),
            child: const Column(
              children: [
                GuestProfileCard(),
                SizedBox(height: 32),
                LanguageSwitch(),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          ShellScrollPadding.of(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.profileScreenTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 24),
            const FinishedBoardsSection(),
            const SizedBox(height: 36),
            const LanguageSwitch(),
            const SizedBox(height: 32),
            const Center(child: SignOutButton()),
            const SizedBox(height: 16),
            const Center(child: DeleteAccountButton()),
          ],
        ),
      ),
    );
  }
}

/// Invites a guest to create an account or sign in, then come back here.
class GuestProfileCard extends StatelessWidget {
  const GuestProfileCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.xlAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: const BoxDecoration(
                  color: AppColors.lavender,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 44,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(
              l10n.guestProfileTitle,
              style: textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.guestProfileMessage,
            style: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => context.go(
              AppRoutes.withReturn(AppRoutes.signUp, AppRoutes.profile),
            ),
            child: Text(l10n.welcomeCreateAccount),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => context.go(
              AppRoutes.withReturn(AppRoutes.signIn, AppRoutes.profile),
            ),
            child: Text(l10n.welcomeSignIn),
          ),
        ],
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

/// Signs the user out; the app stays open in guest mode.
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
    final media = ref.read(mediaCacheProvider);
    final thumbnails = ref.read(thumbnailCacheProvider);
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
      // The next user of this device must not find these photos.
      await media.clear();
      await thumbnails.clear();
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
