import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/boards/application/boards_providers.dart';
import 'package:doodle_rooms/features/community/application/community_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/fake_auth_repository.dart';
import 'helpers/fake_boards_repository.dart';
import 'helpers/fake_community.dart';

void main() {
  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    FakeAuthRepository? repository,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          repository ?? FakeAuthRepository.signedIn(),
        ),
        boardsRepositoryProvider.overrideWithValue(FakeBoardsRepository()),
        communityRepositoryProvider.overrideWithValue(
          FakeCommunityServer().as('user-1'),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DoodleRoomsApp(),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> goTo(
    WidgetTester tester,
    ProviderContainer container,
    String location,
  ) async {
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> submitSignIn(WidgetTester tester) async {
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'layla@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password1');
    await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الدخول'));
    await tester.pumpAndSettle();
  }

  const gateTitle = 'سجّل لتكمل';

  testWidgets('home screen renders in Arabic with RTL by default', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('أهلاً، سارة'), findsOneWidget);
    expect(find.text('ماذا سنرسم اليوم؟'), findsOneWidget);
    expect(find.text('إنشاء لوحة جديدة'), findsOneWidget);
    expect(find.text('انضمام بكود'), findsOneWidget);
    expect(find.text('انضمام عشوائي'), findsOneWidget);
    expect(find.text('لوحاتي النشطة'), findsOneWidget);

    final context = tester.element(find.text('لوحاتي النشطة'));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('switching to English updates text and direction', (
    tester,
  ) async {
    final container = await pumpApp(tester);

    container.read(localeProvider.notifier).setLocale(AppLocales.english);
    await tester.pumpAndSettle();

    expect(find.text('Create a new board'), findsOneWidget);
    final context = tester.element(find.text('My active boards'));
    expect(Directionality.of(context), TextDirection.ltr);
  });

  testWidgets('icon-only buttons expose semantic labels', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);

    expect(find.bySemanticsLabel('الإشعارات'), findsOneWidget);
    expect(find.bySemanticsLabel('الصورة الشخصية لـسارة'), findsOneWidget);
    expect(find.bySemanticsLabel('المجتمع'), findsOneWidget);

    final plus = tester.getSemantics(find.byIcon(Icons.add_rounded));
    expect(plus.label, 'إنشاء لوحة جديدة');
    expect(plus.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });

  testWidgets('plus button opens the create screen', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();

    expect(find.text('لوحة جديدة'), findsOneWidget);
  });

  testWidgets('join card opens the join screen with a back button', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('انضمام بكود'));
    await tester.pumpAndSettle();

    expect(find.text('الانضمام إلى غرفة'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
  });

  group('guest mode', () {
    testWidgets('guests open the app on home without touching the database', (
      tester,
    ) async {
      final repository = FakeAuthRepository();
      await pumpApp(tester, repository: repository);

      expect(find.text('أهلاً بك'), findsOneWidget);
      expect(find.text('إنشاء لوحة جديدة'), findsOneWidget);
      expect(find.text('هنا ستظهر لوحاتك'), findsOneWidget);
      expect(find.text('لا توجد لوحات نشطة بعد'), findsNothing);
      expect(find.text('غرف الرسم'), findsNothing);
      expect(repository.fetchProfileCalls, 0);
    });

    testWidgets('guest avatar is generic', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, repository: FakeAuthRepository());

      expect(find.bySemanticsLabel('ضيف'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('gated actions open the sign-up sheet', (tester) async {
      await pumpApp(tester, repository: FakeAuthRepository());

      Future<void> expectGate(Finder trigger) async {
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        expect(find.text(gateTitle), findsOneWidget);
        expect(find.text('ليس الآن'), findsOneWidget);

        await tester.tap(find.text('ليس الآن'));
        await tester.pumpAndSettle();
        expect(find.text(gateTitle), findsNothing);
        expect(find.text('أهلاً بك'), findsOneWidget);
      }

      await expectGate(find.byIcon(Icons.add_rounded));
      await expectGate(find.text('انضمام بكود'));
      await expectGate(find.text('انضمام عشوائي'));
      await expectGate(find.byIcon(Icons.add_circle_outline_rounded));
      expect(find.text('لوحة جديدة'), findsNothing);
      expect(find.text('الانضمام إلى غرفة'), findsNothing);
    });

    testWidgets('opening a gated route directly shows the welcome screen', (
      tester,
    ) async {
      final container = await pumpApp(tester, repository: FakeAuthRepository());

      await goTo(tester, container, AppRoutes.join);

      expect(find.text('المتابعة كضيف'), findsOneWidget);
      expect(find.text('الانضمام إلى غرفة'), findsNothing);
    });

    testWidgets('signing in from the sheet returns to the gated action', (
      tester,
    ) async {
      final repository = FakeAuthRepository.signedIn(displayName: 'ليلى');
      await repository.signOut();
      await pumpApp(tester, repository: repository);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'تسجيل الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('مرحبًا بعودتك'), findsOneWidget);

      await submitSignIn(tester);

      expect(find.text('لوحة جديدة'), findsOneWidget);
      expect(find.text('مرحبًا بعودتك'), findsNothing);
    });

    testWidgets('signing in after a gated route opens that route', (
      tester,
    ) async {
      final repository = FakeAuthRepository.signedIn();
      await repository.signOut();
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.join);
      await tester.tap(find.text('تسجيل الدخول'));
      await tester.pumpAndSettle();
      await submitSignIn(tester);

      expect(find.text('الانضمام إلى غرفة'), findsWidgets);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً، سارة'), findsOneWidget);
    });

    testWidgets('continuing as guest forgets the return path', (tester) async {
      final repository = FakeAuthRepository.signedIn();
      await repository.signOut();
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.create);
      await tester.tap(find.text('المتابعة كضيف'));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً بك'), findsOneWidget);

      await goTo(tester, container, AppRoutes.signIn);
      await submitSignIn(tester);

      expect(find.text('أهلاً، سارة'), findsOneWidget);
      expect(find.text('لوحة جديدة'), findsNothing);
    });

    testWidgets('profile shows a guest card and returns there after sign-in', (
      tester,
    ) async {
      final repository = FakeAuthRepository.signedIn();
      await repository.signOut();
      await pumpApp(tester, repository: repository);

      await tester.tap(find.bySemanticsLabel('حسابي').first);
      await tester.pumpAndSettle();
      expect(find.text('أنت تتصفح كضيف'), findsOneWidget);
      expect(find.text('تسجيل الخروج'), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'تسجيل الدخول'));
      await tester.pumpAndSettle();
      await submitSignIn(tester);

      expect(find.text('أنت تتصفح كضيف'), findsNothing);
      expect(find.text('تسجيل الخروج'), findsOneWidget);
    });

    testWidgets('guests can switch the language from the profile', (
      tester,
    ) async {
      await pumpApp(tester, repository: FakeAuthRepository());

      await tester.tap(find.bySemanticsLabel('حسابي').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(find.text("You're browsing as a guest"), findsOneWidget);
      final context = tester.element(find.text("You're browsing as a guest"));
      expect(Directionality.of(context), TextDirection.ltr);
    });

    testWidgets('sheet is shown in English', (tester) async {
      final container = await pumpApp(tester, repository: FakeAuthRepository());
      container.read(localeProvider.notifier).setLocale(AppLocales.english);
      await tester.pumpAndSettle();

      expect(find.text('Welcome'), findsOneWidget);
      await tester.tap(find.text('Join with code'));
      await tester.pumpAndSettle();

      expect(find.text('Sign up to continue'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
    });
  });

  group('auth', () {
    testWidgets('signing in opens home with the profile name', (tester) async {
      final repository = FakeAuthRepository.signedIn(displayName: 'ليلى');
      await repository.signOut();
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.welcome);
      await tester.tap(find.text('تسجيل الدخول'));
      await tester.pumpAndSettle();
      await submitSignIn(tester);

      expect(find.text('أهلاً، ليلى'), findsOneWidget);
    });

    testWidgets('sign-in form shows localized validation errors', (
      tester,
    ) async {
      final container = await pumpApp(tester, repository: FakeAuthRepository());

      await goTo(tester, container, AppRoutes.signIn);
      await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الدخول'));
      await tester.pumpAndSettle();

      expect(find.text('أدخل بريدك الإلكتروني.'), findsOneWidget);
      expect(find.text('أدخل كلمة المرور.'), findsOneWidget);
    });

    testWidgets('sign-up checks username availability after a pause', (
      tester,
    ) async {
      final container = await pumpApp(tester, repository: FakeAuthRepository());

      await goTo(tester, container, AppRoutes.signUp);

      final usernameField = find.byType(TextFormField).at(1);
      await tester.enterText(usernameField, 'Taken_Name');
      await tester.pump();
      expect(find.text('جارٍ التحقق من التوفر…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(
        find.text('اسم المستخدم هذا محجوز. جرّب اسمًا آخر.'),
        findsOneWidget,
      );

      await tester.enterText(usernameField, 'free_name');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('اسم المستخدم هذا متاح'), findsOneWidget);
    });

    testWidgets('signed-in users cannot open auth routes', (tester) async {
      final container = await pumpApp(tester);

      for (final route in AppRoutes.authRoutes) {
        await goTo(tester, container, route);

        expect(find.text('أهلاً، سارة'), findsOneWidget, reason: route);
        expect(find.text('مرحبًا بعودتك'), findsNothing, reason: route);
        expect(find.text('غرف الرسم'), findsNothing, reason: route);
      }
    });

    testWidgets('signing out from the profile switches to guest mode', (
      tester,
    ) async {
      final repository = FakeAuthRepository.signedIn();
      await pumpApp(tester, repository: repository);

      await tester.tap(find.bySemanticsLabel('حسابي').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('تسجيل الخروج'));
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();

      expect(repository.signOutCalls, 1);
      expect(find.text('أنت تتصفح كضيف'), findsOneWidget);
    });

    testWidgets('password reset stays on screen until the new password is '
        'saved', (tester) async {
      final repository = FakeAuthRepository.signedIn();
      await repository.signOut();
      final container = await pumpApp(tester, repository: repository);

      await goTo(tester, container, AppRoutes.signIn);
      await tester.tap(find.text('نسيت كلمة المرور؟'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'sara@example.com');
      await tester.tap(find.widgetWithText(FilledButton, 'إرسال الرمز'));
      await tester.pumpAndSettle();
      expect(find.text('sara@example.com'), findsOneWidget);

      // Arabic-Indic digits are accepted; 6 digits submit automatically and
      // sign the user in, but the screen must stay for the new password.
      await tester.enterText(find.byType(TextFormField), '١٢٣٤٥٦');
      await tester.pumpAndSettle();
      expect(find.text('اختر كلمة مرور جديدة'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'newpass123');
      await tester.enterText(find.byType(TextFormField).at(1), 'different1');
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ كلمة المرور'));
      await tester.pumpAndSettle();
      expect(find.text('كلمتا المرور غير متطابقتين.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ كلمة المرور'));
      await tester.pumpAndSettle();

      expect(find.text('أهلاً، سارة'), findsOneWidget);
      expect(find.text('تم تحديث كلمة المرور.'), findsOneWidget);
    });
  });
}
