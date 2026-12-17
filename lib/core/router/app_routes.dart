/// Route paths used with go_router.
abstract final class AppRoutes {
  static const String home = '/home';
  static const String community = '/community';
  static const String create = '/create';
  static const String profile = '/profile';
  static const String join = '/join';

  // Auth screens are nested under /welcome so the location always names the
  // visible screen (the router redirect relies on it) and back navigation
  // follows the nesting.
  static const String welcome = '/welcome';
  static const String signUp = '$welcome/sign-up';
  static const String verifyEmail = '$signUp/verify-email';
  static const String signIn = '$welcome/sign-in';
  static const String forgotPassword = '$signIn/forgot-password';

  /// Routes for signed-out users only.
  static const Set<String> authRoutes = {
    welcome,
    signUp,
    verifyEmail,
    signIn,
    forgotPassword,
  };

  /// Query parameter carrying an email address between auth screens.
  static const String emailParam = 'email';

  static String verifyEmailFor(String email) =>
      Uri(path: verifyEmail, queryParameters: {emailParam: email}).toString();

  static String forgotPasswordFor(String email) => email.isEmpty
      ? forgotPassword
      : Uri(
          path: forgotPassword,
          queryParameters: {emailParam: email},
        ).toString();
}
