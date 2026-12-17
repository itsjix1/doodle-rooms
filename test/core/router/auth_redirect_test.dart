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
  const openRoutes = [AppRoutes.home, AppRoutes.community, AppRoutes.profile];

  String? redirect(
    String location, {
    required bool signedIn,
    bool recovering = false,
    String? returnTo,
  }) => authRedirect(
    location: location,
    isSignedIn: signedIn,
    isRecoveringPassword: recovering,
    returnTo: returnTo,
  );

  group('guest', () {
    test('open routes are reachable', () {
      for (final route in openRoutes) {
        expect(redirect(route, signedIn: false), isNull, reason: route);
      }
    });

    test('account routes go to welcome with a return path', () {
      expect(
        redirect(AppRoutes.create, signedIn: false),
        '${AppRoutes.welcome}?from=%2Fcreate',
      );
      expect(
        redirect(AppRoutes.join, signedIn: false),
        '${AppRoutes.welcome}?from=%2Fjoin',
      );
    });

    test('routes nested under account routes are gated too', () {
      expect(
        authRedirect(
          location: '${AppRoutes.join}/abc123',
          uri: Uri.parse('${AppRoutes.join}/abc123?voice=1'),
          isSignedIn: false,
          isRecoveringPassword: false,
        ),
        AppRoutes.withReturn(AppRoutes.welcome, '/join/abc123?voice=1'),
      );
    });

    test('auth routes are reachable', () {
      for (final route in AppRoutes.authRoutes) {
        expect(redirect(route, signedIn: false), isNull, reason: route);
      }
    });

    test('a stale recovery flag does not open account routes', () {
      expect(
        redirect(AppRoutes.create, signedIn: false, recovering: true),
        startsWith(AppRoutes.welcome),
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

    test('auth routes redirect to the return path', () {
      for (final route in AppRoutes.authRoutes) {
        expect(
          redirect(route, signedIn: true, returnTo: AppRoutes.create),
          AppRoutes.create,
          reason: route,
        );
      }
      expect(
        redirect(AppRoutes.signIn, signedIn: true, returnTo: '/join/abc?x=1'),
        '/join/abc?x=1',
      );
    });

    test('unsafe return paths fall back to home', () {
      for (final returnTo in [
        'https://example.com/create',
        '//example.com/create',
        'create',
        AppRoutes.signIn,
        '${AppRoutes.welcome}?from=%2Fcreate',
        '',
      ]) {
        expect(
          redirect(AppRoutes.signIn, signedIn: true, returnTo: returnTo),
          AppRoutes.home,
          reason: returnTo,
        );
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
