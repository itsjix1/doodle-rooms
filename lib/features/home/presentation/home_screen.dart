import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/account_gate.dart';
import '../../avatar/domain/avatar.dart';
import '../../boards/application/boards_providers.dart';
import '../../community/application/community_providers.dart';
import '../../friends/application/friends_providers.dart';
import '../../ideas/application/daily_idea_providers.dart';
import '../../ideas/presentation/idea_widgets.dart';
import 'widgets/create_board_card.dart';
import 'widgets/guest_boards_prompt.dart';
import 'widgets/home_header.dart';
import 'widgets/join_option_card.dart';
import 'widgets/my_boards_section.dart';
import 'widgets/practice_canvas_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isGuest = !ref.watch(isSignedInProvider);
    final profile = isGuest ? null : ref.watch(currentProfileProvider).value;

    void openGated(String route, {bool push = false}) => requireAccount(
      context,
      () => push ? context.push(route) : context.go(route),
      returnTo: route,
    );

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.ink,
        onRefresh: () async {
          if (isGuest) return;
          try {
            ref
              ..invalidate(noticesProvider)
              ..invalidate(waitingCountProvider)
              ..invalidate(dailyIdeaProvider)
              ..invalidate(myBoardsProvider);
            await ref.read(myBoardsProvider.future);
          } catch (_) {
            // The boards section shows the error with a retry button.
          }
        },
        child: ListView(
          // Pull to refresh even when the content is shorter than the screen.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            ShellScrollPadding.of(context),
          ),
          children: [
            HomeHeader(
              userName: profile?.displayName,
              isGuest: isGuest,
              avatar: profile?.avatar ?? Avatar.none,
              avatarColor: profile?.avatarColor ?? AppColors.lavender,
              frame: profile?.frame,
              waitingCount: ref.watch(waitingCountProvider).value ?? 0,
              onFriendsPressed: isGuest
                  ? null
                  : () => context.push(AppRoutes.friends),
              unreadNotifications: ref.watch(unseenNoticesProvider),
              onNotificationsPressed: () =>
                  openGated(AppRoutes.inbox, push: true),
            ),
            const SizedBox(height: 24),
            const DailyIdeaCard(),
            CreateBoardCard(
              onCreate: () => openGated(AppRoutes.create, push: true),
            ),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: JoinOptionCard(
                      title: l10n.joinByCodeTitle,
                      subtitle: l10n.joinByCodeSubtitle,
                      icon: Icons.tag_rounded,
                      color: AppColors.lavender,
                      onTap: () => openGated(AppRoutes.join, push: true),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: JoinOptionCard(
                      title: l10n.joinRandomTitle,
                      subtitle: l10n.joinRandomSubtitle,
                      icon: Icons.shuffle_rounded,
                      color: AppColors.mustard,
                      onTap: () => openGated(AppRoutes.quickMatch, push: true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Open to guests: nothing is sent or kept.
            PracticeCanvasCard(onTap: () => context.push(AppRoutes.practice)),
            const SizedBox(height: 28),
            Semantics(
              header: true,
              child: Text(l10n.activeBoardsTitle, style: textTheme.titleLarge),
            ),
            const SizedBox(height: 12),
            if (isGuest)
              GuestBoardsPrompt(
                onSignUp: () => context.go(
                  AppRoutes.withReturn(AppRoutes.signUp, AppRoutes.home),
                ),
              )
            else
              MyBoardsSection(
                onCreate: () => openGated(AppRoutes.create, push: true),
              ),
          ],
        ),
      ),
    );
  }
}
