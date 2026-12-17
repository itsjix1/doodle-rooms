import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/account_gate.dart';
import '../data/sample_home_data.dart';
import 'widgets/board_tile.dart';
import 'widgets/create_board_card.dart';
import 'widgets/guest_boards_prompt.dart';
import 'widgets/home_header.dart';
import 'widgets/join_option_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _showComingSoon(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).comingSoon)),
      );
  }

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
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          20,
          16,
          20,
          FloatingNavBar.reservedHeight,
        ),
        children: [
          HomeHeader(
            userName: profile?.displayName,
            isGuest: isGuest,
            avatarColor: profile?.avatarColor ?? AppColors.lavender,
            hasUnreadNotifications: sampleHasUnreadNotifications,
            onNotificationsPressed: () => _showComingSoon(context),
          ),
          const SizedBox(height: 24),
          CreateBoardCard(onCreate: () => openGated(AppRoutes.create)),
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
                    onTap: () => openGated(AppRoutes.join, push: true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.activeBoardsTitle,
                    style: textTheme.titleLarge,
                  ),
                ),
              ),
              if (!isGuest)
                TextButton(
                  onPressed: () => _showComingSoon(context),
                  child: Text(l10n.viewAll),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (isGuest)
            GuestBoardsPrompt(
              onSignUp: () => context.go(
                AppRoutes.withReturn(AppRoutes.signUp, AppRoutes.home),
              ),
            )
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < sampleActiveBoards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    Expanded(
                      child: BoardTile(
                        board: sampleActiveBoards[i],
                        onTap: () => _showComingSoon(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
