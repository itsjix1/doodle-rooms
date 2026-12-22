import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/account/presentation/account_screen.dart';
import '../../features/account/presentation/change_email_screen.dart';
import '../../features/account/presentation/change_name_screens.dart';
import '../../features/account/presentation/change_password_screen.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/auth/presentation/verify_email_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/avatar/presentation/avatar_editor_screen.dart';
import '../../features/avatar/presentation/avatar_picker_screen.dart';
import '../../features/boards/domain/board.dart';
import '../../features/boards/presentation/board_room_screen.dart';
import '../../features/boards/presentation/create_board_screen.dart';
import '../../features/boards/presentation/join_board_screen.dart';
import '../../features/boards/presentation/quick_match_screen.dart';
import '../../features/canvas/presentation/practice_canvas_screen.dart';
import '../../features/community/presentation/community_screen.dart';
import '../../features/community/presentation/event_views.dart';
import '../../features/community/presentation/inbox_screen.dart';
import '../../features/community/presentation/my_posts_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/progress/presentation/achievements_screen.dart';
import '../../features/progress/presentation/rewards_screen.dart';
import 'app_routes.dart';
import 'app_shell.dart';
import 'auth_redirect.dart';

/// Everything the redirect depends on, so that one sign-in (which changes
/// the user and starts loading their profile) refreshes the router once.
final _redirectInputsProvider = Provider<(bool, bool, ProfileStatus)>(
  (ref) => (
    ref.watch(isSignedInProvider),
    ref.watch(passwordRecoveryProvider),
    ref.watch(profileStatusProvider),
  ),
);

final routerProvider = Provider<GoRouter>((ref) {
  // Re-runs the redirect when the auth state changes, without rebuilding
  // the router (which would reset navigation).
  final refresh = ValueNotifier<int>(0);
  ref.listen(_redirectInputsProvider, (_, _) => refresh.value++);

  String emailFrom(GoRouterState state) =>
      state.uri.queryParameters[AppRoutes.emailParam] ?? '';

  // Where to take a guest after they sign in or sign up. Picked up from the
  // `from` parameter when the auth flow starts, because the auth screens
  // navigate between each other without carrying it. Kept here rather than
  // in a provider so the redirect never notifies listeners mid-build. When
  // the account still needs completing, it travels on as the `from`
  // parameter of the onboarding route.
  String? pendingReturn;

  String? redirect(BuildContext context, GoRouterState state) {
    final location = state.matchedLocation;
    final isSignedIn = ref.read(isSignedInProvider);
    final from = state.uri.queryParameters[AppRoutes.fromParam];
    final onAuthRoute = AppRoutes.isAuthRoute(location);

    if (!isSignedIn) {
      if (onAuthRoute) {
        if (from != null) pendingReturn = safeReturnPath(from);
      } else if (!AppRoutes.needsAccount(location)) {
        // The guest left the auth flow: forget the abandoned return path.
        pendingReturn = null;
      }
    } else if (!onAuthRoute &&
        location != AppRoutes.onboarding &&
        state.uri.toString() != pendingReturn) {
      // Signed in and somewhere else than the return path: it was used or
      // abandoned. It is not cleared on the way there, so that a refresh
      // that re-runs this redirect for the previous (auth) location still
      // leads to the same place.
      pendingReturn = null;
    }

    final target = authRedirect(
      location: location,
      uri: state.uri,
      isSignedIn: isSignedIn,
      isRecoveringPassword: ref.read(passwordRecoveryProvider),
      profileStatus: ref.read(profileStatusProvider),
      returnTo: from ?? pendingReturn,
    );
    return target;
  }

  final router = GoRouter(
    initialLocation: AppRoutes.home,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(path: '/', redirect: (_, _) => AppRoutes.home),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
        routes: [
          GoRoute(
            path: 'sign-up',
            builder: (context, state) => const SignUpScreen(),
            routes: [
              GoRoute(
                path: 'verify-email',
                redirect: (context, state) =>
                    emailFrom(state).isEmpty ? AppRoutes.signUp : null,
                builder: (context, state) =>
                    VerifyEmailScreen(email: emailFrom(state)),
              ),
            ],
          ),
          GoRoute(
            path: 'sign-in',
            builder: (context, state) => const SignInScreen(),
            routes: [
              GoRoute(
                path: 'forgot-password',
                builder: (context, state) =>
                    ForgotPasswordScreen(initialEmail: emailFrom(state)),
              ),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.community,
                builder: (context, state) => const CommunityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      // Task screens: full-screen routes above the shell, without the
      // bottom navigation.
      GoRoute(
        path: AppRoutes.create,
        builder: (context, state) {
          final visibility = BoardVisibility.fromName(
            state.uri.queryParameters[AppRoutes.visibilityParam],
          );
          return CreateBoardScreen(
            initialVisibility: visibility,
            withIdea: state.uri.queryParameters.containsKey(
              AppRoutes.ideaParam,
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.practice,
        builder: (context, state) => const PracticeCanvasScreen(),
      ),
      GoRoute(
        path: AppRoutes.join,
        builder: (context, state) => JoinBoardScreen(
          initialCode: state.uri.queryParameters[AppRoutes.codeParam] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.quickMatch,
        builder: (context, state) => const QuickMatchScreen(),
      ),
      GoRoute(
        path: AppRoutes.inbox,
        builder: (context, state) => const InboxScreen(),
      ),
      GoRoute(
        path: AppRoutes.myPosts,
        builder: (context, state) => const MyPostsScreen(),
      ),
      GoRoute(
        path: AppRoutes.achievements,
        builder: (context, state) => const AchievementsScreen(),
      ),
      GoRoute(
        path: AppRoutes.rewards,
        builder: (context, state) => const RewardsScreen(),
      ),
      GoRoute(
        path: AppRoutes.friends,
        builder: (context, state) => const FriendsScreen(),
      ),
      GoRoute(
        path: AppRoutes.pastEvents,
        builder: (context, state) => const PastEventsScreen(),
      ),
      GoRoute(
        path: AppRoutes.account,
        builder: (context, state) => const AccountScreen(),
        routes: [
          GoRoute(
            path: 'picture',
            builder: (context, state) => const AvatarPickerScreen(),
            routes: [
              GoRoute(
                path: 'draw',
                builder: (context, state) => const AvatarEditorScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'name',
            builder: (context, state) => const ChangeDisplayNameScreen(),
          ),
          GoRoute(
            path: 'username',
            builder: (context, state) => const ChangeUsernameScreen(),
          ),
          GoRoute(
            path: 'email',
            builder: (context, state) => const ChangeEmailScreen(),
          ),
          GoRoute(
            path: 'password',
            builder: (context, state) => const ChangePasswordScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '${AppRoutes.board}/:id',
        builder: (context, state) =>
            BoardRoomScreen(boardId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
