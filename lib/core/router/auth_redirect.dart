import 'app_routes.dart';

/// Decides where to send the user based on their auth state.
///
/// - Signed out: only auth routes are reachable; anything else goes to
///   [AppRoutes.welcome].
/// - Signed in: auth routes go to [AppRoutes.home], except the reset
///   password screen while a password recovery is in progress.
///
/// [location] is the matched path without query parameters. Returns null to
/// stay on [location].
String? authRedirect({
  required String location,
  required bool isSignedIn,
  required bool isRecoveringPassword,
}) {
  final onAuthRoute =
      location == AppRoutes.welcome ||
      location.startsWith('${AppRoutes.welcome}/');

  if (!isSignedIn) return onAuthRoute ? null : AppRoutes.welcome;

  if (isRecoveringPassword && location == AppRoutes.forgotPassword) {
    return null;
  }
  return onAuthRoute ? AppRoutes.home : null;
}
