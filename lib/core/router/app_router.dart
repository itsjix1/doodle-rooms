import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/auth/presentation/verify_email_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/community/presentation/community_screen.dart';
import '../../features/create/presentation/create_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/join/presentation/join_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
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
                path: AppRoutes.create,
                builder: (context, state) => const CreateScreen(),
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
      GoRoute(
        path: AppRoutes.join,
        builder: (context, state) => const JoinScreen(),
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
