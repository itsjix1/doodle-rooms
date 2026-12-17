import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/router/auth_redirect.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const appRoutes = [
    AppRoutes.home,
    AppRoutes.community,
    AppRoutes.create,
    AppRoutes.profile,
    AppRoutes.join,
  ];

  String? redirect(
    String location, {
    required bool signedIn,
    bool recovering = false,
  }) => authRedirect(
    location: location,
    isSignedIn: signedIn,
    isRecoveringPassword: recovering,
  );

  group('signed out', () {
    test('app routes redirect to welcome', () {
      for (final route in appRoutes) {
        expect(redirect(route, signedIn: false), AppRoutes.welcome);
      }
    });

    test('auth routes are reachable', () {
      for (final route in AppRoutes.authRoutes) {
        expect(redirect(route, signedIn: false), isNull, reason: route);
      }
    });

    test('a stale recovery flag does not open app routes', () {
      expect(
        redirect(AppRoutes.home, signedIn: false, recovering: true),
        AppRoutes.welcome,
      );
    });
  });

  group('signed in', () {
    test('app routes are reachable', () {
      for (final route in appRoutes) {
        expect(redirect(route, signedIn: true), isNull, reason: route);
      }
    });

    test('auth routes redirect to home', () {
      for (final route in AppRoutes.authRoutes) {
        expect(redirect(route, signedIn: true), AppRoutes.home, reason: route);
      }
    });

    test('password recovery keeps the user on the reset screen only', () {
      expect(
        redirect(AppRoutes.forgotPassword, signedIn: true, recovering: true),
        isNull,
      );
      expect(
        redirect(AppRoutes.signIn, signedIn: true, recovering: true),
        AppRoutes.home,
      );
      expect(
        redirect(AppRoutes.home, signedIn: true, recovering: true),
        isNull,
      );
    });
  });
}
