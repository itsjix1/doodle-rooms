import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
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

    expect(
      find.bySemanticsLabel('الإشعارات، لديك إشعارات جديدة'),
      findsOneWidget,
    );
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
}
