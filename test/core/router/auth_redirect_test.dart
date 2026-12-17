import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/router/auth_redirect.dart';
import 'package:doodle_rooms/features/auth/domain/profile_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const appRoutes = [
    AppRoutes.home,
    AppRoutes.community,
    AppRoutes.create,
    AppRoutes.profile,
    AppRoutes.join,
    AppRoutes.quickMatch,
    '/board/some-id',
  ];
  const openRoutes = [AppRoutes.home, AppRoutes.community, AppRoutes.profile];

  String? redirect(
    String location, {
    required bool signedIn,
    bool recovering = false,
    ProfileStatus? profile,
    String? returnTo,
    Uri? uri,
  }) => authRedirect(
    location: location,
    uri: uri,
    isSignedIn: signedIn,
    isRecoveringPassword: recovering,
    profileStatus:
        profile ??
        (signedIn ? ProfileStatus.complete : ProfileStatus.signedOut),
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
      expect(
        redirect(AppRoutes.quickMatch, signedIn: false),
        '${AppRoutes.welcome}?from=%2Fquick-match',
      );
    });

    test('rooms are gated and come back after signing in', () {
      final room = AppRoutes.boardPath('b-1');
      expect(
        redirect(room, signedIn: false),
        AppRoutes.withReturn(AppRoutes.welcome, room),
      );
      expect(redirect(AppRoutes.signIn, signedIn: true, returnTo: room), room);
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

    test('onboarding sends guests home', () {
      expect(redirect(AppRoutes.onboarding, signedIn: false), AppRoutes.home);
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

  group('signed in without a profile', () {
    String? missing(String location, {String? returnTo, Uri? uri}) => redirect(
      location,
      signedIn: true,
      profile: ProfileStatus.missing,
      returnTo: returnTo,
      uri: uri,
    );

    test('every route goes to onboarding, keeping the location', () {
      for (final route in appRoutes) {
        expect(
          missing(route),
          AppRoutes.withReturn(AppRoutes.onboarding, route),
          reason: route,
        );
      }
      expect(
        missing('/join/abc', uri: Uri.parse('/join/abc?x=1')),
        AppRoutes.withReturn(AppRoutes.onboarding, '/join/abc?x=1'),
      );
    });

    test('auth routes go to onboarding with the saved return path', () {
      for (final route in AppRoutes.authRoutes) {
        expect(
          missing(route, returnTo: AppRoutes.create),
          '${AppRoutes.onboarding}?from=%2Fcreate',
          reason: route,
        );
        expect(missing(route), AppRoutes.onboarding, reason: route);
      }
    });

    test('unsafe return paths are dropped on the way to onboarding', () {
      expect(
        missing(AppRoutes.signIn, returnTo: 'https://example.com'),
        AppRoutes.onboarding,
      );
      expect(
        missing(AppRoutes.signIn, returnTo: AppRoutes.onboarding),
        AppRoutes.onboarding,
      );
    });

    test('onboarding itself stays', () {
      expect(missing(AppRoutes.onboarding, returnTo: '/create'), isNull);
    });

    test('password recovery still keeps the reset screen', () {
      expect(
        redirect(
          AppRoutes.forgotPassword,
          signedIn: true,
          recovering: true,
          profile: ProfileStatus.missing,
        ),
        isNull,
      );
    });
  });

  group('signed in, profile loading', () {
    test('nothing moves until the profile is known', () {
      for (final route in [
        ...appRoutes,
        ...AppRoutes.authRoutes,
        AppRoutes.onboarding,
      ]) {
        expect(
          redirect(
            route,
            signedIn: true,
            profile: ProfileStatus.loading,
            returnTo: AppRoutes.create,
          ),
          isNull,
          reason: route,
        );
      }
    });
  });

  group('signed in with a profile', () {
    test('onboarding goes to the return path, or home', () {
      expect(
        redirect(AppRoutes.onboarding, signedIn: true, returnTo: '/join/x'),
        '/join/x',
      );
      expect(redirect(AppRoutes.onboarding, signedIn: true), AppRoutes.home);
      expect(
        redirect(
          AppRoutes.onboarding,
          signedIn: true,
          returnTo: AppRoutes.onboarding,
        ),
        AppRoutes.home,
      );
    });
  });

  group('signed in, profile fetch failed', () {
    test('onboarding stays, auth routes leave, app routes stay', () {
      String? unknown(String location) => redirect(
        location,
        signedIn: true,
        profile: ProfileStatus.unknown,
        returnTo: AppRoutes.create,
      );
      expect(unknown(AppRoutes.onboarding), isNull);
      expect(unknown(AppRoutes.signIn), AppRoutes.create);
      expect(unknown(AppRoutes.home), isNull);
    });
  });

  test('safeReturnPath rejects onboarding', () {
    expect(safeReturnPath(AppRoutes.onboarding), isNull);
    expect(safeReturnPath('${AppRoutes.onboarding}?from=%2Fcreate'), isNull);
  });
}
