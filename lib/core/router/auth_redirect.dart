import '../../features/auth/domain/profile_status.dart';
import 'app_routes.dart';

/// Decides where to send the user based on their auth state.
///
/// - Guests (signed out) can browse every route except the ones in
///   [AppRoutes.accountRoutes], which go to [AppRoutes.welcome] carrying
///   the original location as a return path, and [AppRoutes.onboarding],
///   which goes home.
/// - Signed in without a profile ([ProfileStatus.missing]): every route goes
///   to [AppRoutes.onboarding], carrying the return path along.
/// - Signed in: auth routes and onboarding go to [returnTo] when it is a
///   safe in-app location, otherwise to [AppRoutes.home]. While the profile
///   is loading, auth routes and onboarding stay put so the return path is
///   not lost. The reset password screen stays open while a password
///   recovery is in progress.
///
/// [location] is the matched path without query parameters; [uri] is the
/// full location used as the return path. Returns null to stay.
String? authRedirect({
  required String location,
  required bool isSignedIn,
  required bool isRecoveringPassword,
  ProfileStatus profileStatus = ProfileStatus.complete,
  Uri? uri,
  String? returnTo,
}) {
  final onAuthRoute = AppRoutes.isAuthRoute(location);
  final onOnboarding = location == AppRoutes.onboarding;

  if (!isSignedIn) {
    if (onOnboarding) return AppRoutes.home;
    if (!AppRoutes.needsAccount(location)) return null;
    return AppRoutes.withReturn(
      AppRoutes.welcome,
      (uri ?? Uri(path: location)).toString(),
    );
  }

  if (isRecoveringPassword && location == AppRoutes.forgotPassword) {
    return null;
  }

  final leaveTo = safeReturnPath(returnTo) ?? AppRoutes.home;
  switch (profileStatus) {
    case ProfileStatus.loading:
      return null;
    case ProfileStatus.missing:
      if (onOnboarding) return null;
      final from = onAuthRoute
          ? safeReturnPath(returnTo)
          : safeReturnPath((uri ?? Uri(path: location)).toString());
      return AppRoutes.withReturn(AppRoutes.onboarding, from);
    case ProfileStatus.unknown:
      // Keep an incomplete account on onboarding until the retry tells.
      if (onOnboarding) return null;
      return onAuthRoute ? leaveTo : null;
    case ProfileStatus.complete:
    case ProfileStatus.signedOut:
      return onAuthRoute || onOnboarding ? leaveTo : null;
  }
}

/// [path] if it is an in-app location that is fine to open after signing
/// in, otherwise null. Rejects external URLs, auth routes and onboarding.
String? safeReturnPath(String? path) {
  if (path == null || !path.startsWith('/') || path.startsWith('//')) {
    return null;
  }
  final uri = Uri.tryParse(path);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (AppRoutes.isAuthRoute(uri.path) || uri.path == AppRoutes.onboarding) {
    return null;
  }
  return path;
}
