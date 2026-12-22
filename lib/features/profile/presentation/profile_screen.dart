import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../boards/application/boards_providers.dart';
import '../../community/application/community_providers.dart';
import '../../friends/application/friends_providers.dart';
import '../../progress/application/progress_providers.dart';
import '../../progress/presentation/widgets/progress_widgets.dart';
import '../../scrapbook/application/scrapbook_providers.dart';
import 'widgets/delete_account_button.dart';
import 'widgets/finished_boards_section.dart';
import 'widgets/language_switch.dart';
import 'widgets/profile_header.dart';

/// Profile: who the user is, their level, their finished boards, sign-out and account
/// deletion; for guests, a card inviting them to create an account or sign in,
/// and the language switch (users have it on the account screen).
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
      child: RefreshIndicator(
        color: AppColors.ink,
        onRefresh: () async {
          try {
            ref
              ..invalidate(progressProvider)
              ..invalidate(waitingCountProvider)
              ..invalidate(finishedBoardsProvider);
            await ref.read(finishedBoardsProvider.future);
          } catch (_) {
            // The section shows the error with a retry button.
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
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
              const SizedBox(height: 16),
              const ProfileHeader(),
              const SizedBox(height: 20),
              const ProgressCard(),
              const SizedBox(height: 12),
              const FriendsTile(),
              const SizedBox(height: 28),
              const FinishedBoardsSection(),
              const SizedBox(height: 36),
              const Center(child: SignOutButton()),
              const SizedBox(height: 16),
              const Center(child: DeleteAccountButton()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the friends, with how many requests and invites wait.
class FriendsTile extends ConsumerWidget {
  const FriendsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final waiting = ref.watch(waitingCountProvider).value ?? 0;
    return Semantics(
      container: true,
      button: true,
      label: waiting > 0 ? l10n.friendsWaitingLabel(waiting) : null,
      excludeSemantics: waiting > 0,
      onTap: () => context.push(AppRoutes.friends),
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: AppColors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: const Icon(Icons.group_outlined, color: AppColors.ink),
          title: Text(l10n.friendsTitle),
          trailing: waiting > 0
              ? PillLabel(text: '$waiting', backgroundColor: AppColors.pink)
              : null,
          onTap: () => context.push(AppRoutes.friends),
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
