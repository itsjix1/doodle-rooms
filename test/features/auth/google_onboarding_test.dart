import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/auth/presentation/widgets/form_error_banner.dart';
import 'package:doodle_rooms/features/auth/presentation/widgets/google_sign_in_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  const googleAr = 'المتابعة باستخدام Google';
  const googleEn = 'Continue with Google';
  const onboardingAr = 'أكمل إعداد حسابك';
  const onboardingEn = 'Complete your account';
  const underAgeTitleEn = "Sorry, you can't join yet";

  /// Picks [date] in the date picker of the birth date field (English).
  Future<void> pickBirthDate(WidgetTester tester, DateTime date) async {
    await tester.tap(find.widgetWithText(TextFormField, 'Date of birth'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      '${date.month}/${date.day}/${date.year}',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> enterUsername(WidgetTester tester, String username) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      username,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
  }

  Future<void> submitOnboarding(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
  }

  DateTime yearsAgo(int years) {
    final now = DateTime.now();
    return DateTime(now.year - years, now.month, now.day);
  }

  group('Google button', () {
    testWidgets('is on the welcome, sign-in and sign-up screens', (
      tester,
    ) async {
      final container = await pumpApp(tester, repository: FakeAuthRepository());

      for (final route in [
        AppRoutes.welcome,
        AppRoutes.signIn,
        AppRoutes.signUp,
      ]) {
        await goTo(tester, container, route);
        expect(find.text(googleAr), findsOneWidget, reason: route);
        final logo = tester.widget<Image>(
          find.descendant(
            of: find.byType(GoogleSignInButton),
            matching: find.byType(Image),
          ),
        );
        expect(
          (logo.image as AssetImage).assetName,
          GoogleSignInButton.logoAsset,
        );
      }
    });

    testWidgets('cancelling the account picker is silent', (tester) async {
      final repository = FakeAuthRepository()
        ..googleOutcome = FakeGoogleOutcome.cancel;
      final container = await pumpApp(tester, repository: repository);

      for (final route in [AppRoutes.welcome, AppRoutes.signIn]) {
        await goTo(tester, container, route);
        await tester.tap(find.text(googleAr));
        await tester.pumpAndSettle();

        expect(currentLocation(container), route);
        expect(find.byType(FormErrorBanner), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      expect(repository.googleSignInCalls, 2);
    });

    testWidgets('a failure shows a localized message', (tester) async {
      const message =
          'تعذّر تسجيل الدخول باستخدام Google. يُرجى المحاولة مرة أخرى.';
      final repository = FakeAuthRepository()
        ..googleOutcome = FakeGoogleOutcome.fail;
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.signIn);
      await tester.tap(find.text(googleAr));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(FormErrorBanner),
          matching: find.text(message),
        ),
        findsOneWidget,
      );

      await goTo(tester, container, AppRoutes.welcome);
      await tester.tap(find.text(googleAr));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(message),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an existing account goes straight to the return path', (
      tester,
    ) async {
      final repository = FakeAuthRepository.signedIn();
      await repository.signOut();
      repository.googleOutcome = FakeGoogleOutcome.existingUser;
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.join);
      await tester.tap(find.text(googleAr));
      await tester.pumpAndSettle();

      expect(currentLocation(container), AppRoutes.join);
      expect(find.text('الانضمام إلى غرفة'), findsWidgets);
      expect(find.text(onboardingAr), findsNothing);
    });
  });

  group('onboarding', () {
    testWidgets('a new Google user completes their account, then goes to '
        'the saved return path', (tester) async {
      final repository = FakeAuthRepository();
      final container = await pumpApp(
        tester,
        repository: repository,
        locale: AppLocales.english,
      );

      await goTo(tester, container, AppRoutes.create);
      await tester.tap(find.text(googleEn));
      await tester.pumpAndSettle();

      expect(find.text(onboardingEn), findsOneWidget);
      expect(
        currentLocation(container),
        AppRoutes.withReturn(AppRoutes.onboarding, AppRoutes.create),
      );
      // Prefilled from the Google account.
      expect(
        find.widgetWithText(TextFormField, FakeAuthRepository.googleName),
        findsOneWidget,
      );

      await enterUsername(tester, 'layla_a');
      expect(find.text('This username is available'), findsOneWidget);
      await pickBirthDate(tester, DateTime(1995, 4, 12));
      await submitOnboarding(tester);

      final call = repository.completeProfileCalls.single;
      expect(call.username, 'layla_a');
      expect(call.displayName, FakeAuthRepository.googleName);
      expect(call.birthDate, DateTime(1995, 4, 12));
      expect(currentLocation(container), AppRoutes.create);
      expect(find.text('New board'), findsOneWidget);
    });

    testWidgets('an incomplete account cannot leave onboarding except by '
        'signing out', (tester) async {
      final repository = FakeAuthRepository.incompleteGoogleUser();
      final container = await pumpApp(tester, repository: repository);

      expect(find.text(onboardingAr), findsOneWidget);
      for (final route in [
        AppRoutes.home,
        AppRoutes.profile,
        AppRoutes.create,
        AppRoutes.signIn,
      ]) {
        await goTo(tester, container, route);
        expect(find.text(onboardingAr), findsOneWidget, reason: route);
        expect(
          currentLocation(container),
          startsWith(AppRoutes.onboarding),
          reason: route,
        );
      }
      expect(find.bySemanticsLabel('الملف الشخصي'), findsNothing);

      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();

      expect(repository.signOutCalls, 1);
      expect(currentLocation(container), AppRoutes.home);
      expect(find.text('أهلاً بك'), findsOneWidget);
    });

    testWidgets('form errors are localized and shown inline', (tester) async {
      await pumpApp(
        tester,
        repository: FakeAuthRepository.incompleteGoogleUser(),
      );

      await tester.enterText(find.byType(TextFormField).first, '');
      await tester.tap(find.widgetWithText(FilledButton, 'متابعة'));
      await tester.pumpAndSettle();

      expect(find.text('أدخل الاسم الظاهر.'), findsOneWidget);
      expect(find.text('اختر اسم مستخدم.'), findsOneWidget);
      expect(find.text('اختر تاريخ ميلادك.'), findsOneWidget);
    });

    testWidgets('a taken username is shown on the field', (tester) async {
      final repository = FakeAuthRepository.incompleteGoogleUser()
        ..completeProfileFailure = AuthFailure.usernameTaken;
      final container = await pumpApp(
        tester,
        repository: repository,
        locale: AppLocales.english,
      );

      await enterUsername(tester, 'layla_a');
      await pickBirthDate(tester, DateTime(1995, 4, 12));
      await submitOnboarding(tester);

      expect(find.text('This username is taken. Try another one.'), findsOne);
      expect(find.byType(FormErrorBanner), findsNothing);
      expect(currentLocation(container), startsWith(AppRoutes.onboarding));
    });

    testWidgets('other server errors show a banner', (tester) async {
      final repository = FakeAuthRepository.incompleteGoogleUser()
        ..completeProfileFailure = AuthFailure.invalidDisplayName;
      await pumpApp(tester, repository: repository, locale: AppLocales.english);

      await enterUsername(tester, 'layla_a');
      await pickBirthDate(tester, DateTime(1995, 4, 12));
      await submitOnboarding(tester);

      expect(
        find.descendant(
          of: find.byType(FormErrorBanner),
          matching: find.text(
            "This display name can't be used. Try another one.",
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('under 13', () {
    Future<FakeAuthRepository> runUnderAgeFlow(
      WidgetTester tester, {
      required DateTime birthDate,
      AuthFailure? serverFailure,
      AuthFailure? deleteFailure,
    }) async {
      final repository = FakeAuthRepository.incompleteGoogleUser()
        ..completeProfileFailure = serverFailure
        ..deleteFailure = deleteFailure;
      await pumpApp(tester, repository: repository, locale: AppLocales.english);

      await enterUsername(tester, 'young_one');
      await pickBirthDate(tester, birthDate);
      // No inline age error: being under age is handled on submit.
      expect(find.textContaining('at least 13'), findsNothing);
      await submitOnboarding(tester);
      return repository;
    }

    testWidgets('shows a friendly message, deletes the account, then signs '
        'out to home as a guest', (tester) async {
      final repository = await runUnderAgeFlow(tester, birthDate: yearsAgo(12));

      expect(find.text(underAgeTitleEn), findsOneWidget);
      expect(
        find.textContaining("We haven't kept any of your details"),
        findsOne,
      );
      expect(repository.completeProfileCalls, isEmpty);
      expect(repository.deleteIncompleteAccountCalls, 1);
      expect(repository.deletedUserIds, {FakeAuthRepository.googleUserId});
      expect(repository.signOutCalls, 0);

      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();

      expect(repository.signOutCalls, 1);
      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text(onboardingEn), findsNothing);
    });

    testWidgets('the server saying under age runs the same flow', (
      tester,
    ) async {
      final repository = await runUnderAgeFlow(
        tester,
        birthDate: DateTime(1995, 4, 12),
        serverFailure: AuthFailure.tooYoung,
      );

      expect(find.text(underAgeTitleEn), findsOneWidget);
      expect(repository.deleteIncompleteAccountCalls, 1);
    });

    testWidgets('deleting can be retried after a failure', (tester) async {
      final repository = await runUnderAgeFlow(
        tester,
        birthDate: yearsAgo(10),
        deleteFailure: AuthFailure.network,
      );

      expect(
        find.text(
          "We couldn't finish removing your details. Check your connection "
          'and try again.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'OK'), findsNothing);

      repository.deleteFailure = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();

      expect(repository.deleteIncompleteAccountCalls, 2);
      expect(repository.deletedUserIds, {FakeAuthRepository.googleUserId});
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();
      expect(repository.signOutCalls, 1);
      expect(find.text('Welcome'), findsOneWidget);
    });

    testWidgets('exactly 13 today is old enough', (tester) async {
      final repository = await runUnderAgeFlow(tester, birthDate: yearsAgo(13));

      expect(find.text(underAgeTitleEn), findsNothing);
      expect(repository.deleteIncompleteAccountCalls, 0);
      expect(repository.completeProfileCalls, hasLength(1));
    });
  });
}
