import '../../features/boards/domain/board.dart';

/// Route paths used with go_router.
abstract final class AppRoutes {
  static const String home = '/home';
  static const String community = '/community';
  static const String create = '/create';
  static const String profile = '/profile';
  static const String join = '/join';
  static const String quickMatch = '/quick-match';

  /// Notices about the user's works in the community.
  static const String inbox = '/inbox';

  /// The posts the user has a part in.
  static const String myPosts = '/my-posts';

  /// Local canvas for trying the tools; open to guests.
  static const String practice = '/practice';

  /// A board's room is `/board/<id>`; see [boardPath].
  static const String board = '/board';

  /// Editing the account, and one screen for each thing to change.
  static const String account = '/account';
  static const String avatar = '$account/picture';
  static const String avatarDrawing = '$avatar/draw';
  static const String accountName = '$account/name';
  static const String accountUsername = '$account/username';
  static const String accountEmail = '$account/email';
  static const String accountPassword = '$account/password';

  static const String achievements = '/achievements';

  /// Frames and titles to wear, and the brushes.
  static const String rewards = '/rewards';

  /// Friends, requests, invites and blocked people.
  static const String friends = '/friends';

  /// The weekly events before the current one.
  static const String pastEvents = '/past-events';

  /// Query parameter of [create]: with the idea of the day.
  static const String ideaParam = 'idea';

  /// Query parameter of [create] preselecting the visibility (`public`).
  static const String visibilityParam = 'visibility';

  /// Query parameter of [join] prefilling the code.
  static const String codeParam = 'code';

  /// Account completion for users signed in without a profile (Google).
  /// Carries the return path in [fromParam], like the auth routes.
  static const String onboarding = '/onboarding';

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

  /// Routes that need an account. Guests who open one are sent to
  /// [welcome] with a return path. Sub-routes are gated too, so future room
  /// routes nested under these are covered; add new top-level ones here.
  static const Set<String> accountRoutes = {
    create,
    join,
    quickMatch,
    board,
    inbox,
    myPosts,
    account,
    achievements,
    rewards,
    friends,
    pastEvents,
  };

  /// Query parameter carrying an email address between auth screens.
  static const String emailParam = 'email';

  /// Query parameter on auth routes naming where to go after signing in.
  static const String fromParam = 'from';

  static bool isAuthRoute(String location) =>
      location == welcome || location.startsWith('$welcome/');

  static bool needsAccount(String location) => accountRoutes.any(
    (route) => location == route || location.startsWith('$route/'),
  );

  static String verifyEmailFor(String email) =>
      Uri(path: verifyEmail, queryParameters: {emailParam: email}).toString();

  static String forgotPasswordFor(String email) => email.isEmpty
      ? forgotPassword
      : Uri(
          path: forgotPassword,
          queryParameters: {emailParam: email},
        ).toString();

  static String boardPath(String boardId) =>
      '$board/${Uri.encodeComponent(boardId)}';

  static String createWith({BoardVisibility? visibility, bool idea = false}) =>
      visibility == null && !idea
      ? create
      : Uri(
          path: create,
          queryParameters: {
            visibilityParam: ?visibility?.name,
            if (idea) ideaParam: 'today',
          },
        ).toString();

  /// [authRoute] with a return path for after signing in or signing up.
  static String withReturn(String authRoute, String? from) =>
      from == null || from.isEmpty
      ? authRoute
      : Uri(path: authRoute, queryParameters: {fromParam: from}).toString();
}
