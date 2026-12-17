import 'app_routes.dart';

/// Decides where to send the user based on their auth state.
///
/// - Guests (signed out) can browse every route except the ones in
///   [AppRoutes.accountRoutes], which go to [AppRoutes.welcome] carrying
///   the original location as a return path.
/// - Signed in: auth routes go to [returnTo] when it is a safe in-app
///   location, otherwise to [AppRoutes.home]. The reset password screen
///   stays open while a password recovery is in progress.
///
/// [location] is the matched path without query parameters; [uri] is the
/// full location used as the return path. Returns null to stay.
String? authRedirect({
  required String location,
  required bool isSignedIn,
  required bool isRecoveringPassword,
  Uri? uri,
  String? returnTo,
}) {
  final onAuthRoute = AppRoutes.isAuthRoute(location);

  if (!isSignedIn) {
    if (!AppRoutes.needsAccount(location)) return null;
    return AppRoutes.withReturn(
      AppRoutes.welcome,
      (uri ?? Uri(path: location)).toString(),
    );
  }

  if (isRecoveringPassword && location == AppRoutes.forgotPassword) {
    return null;
  }
  return onAuthRoute ? safeReturnPath(returnTo) ?? AppRoutes.home : null;
}

/// [path] if it is an in-app location that is fine to open after signing
/// in, otherwise null. Rejects external URLs and auth routes.
String? safeReturnPath(String? path) {
  if (path == null || !path.startsWith('/') || path.startsWith('//')) {
    return null;
  }
  final uri = Uri.tryParse(path);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (AppRoutes.isAuthRoute(uri.path)) return null;
  return path;
}
