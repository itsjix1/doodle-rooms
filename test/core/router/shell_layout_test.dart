import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/widgets/floating_nav_bar.dart';
import 'package:doodle_rooms/core/widgets/task_scaffold.dart';
import 'package:doodle_rooms/features/boards/presentation/create_board_screen.dart';
import 'package:doodle_rooms/features/home/presentation/widgets/board_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/pump_app.dart';

/// Device pixel ratio of [pumpApp]'s screen.
const double _dpr = 3;

/// System bottom inset (a three-button navigation bar), in logical pixels.
const double _systemInset = 48;

void main() {
  late FakeBoardsRepository boards;

  setUp(() => boards = FakeBoardsRepository());

  /// [pumpApp] on a phone with a system navigation bar at the bottom.
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    bool signedIn = true,
  }) async {
    tester.view.padding = const FakeViewPadding(bottom: _systemInset * _dpr);
    tester.view.viewPadding = const FakeViewPadding(
      bottom: _systemInset * _dpr,
    );
    final repository = FakeAuthRepository.signedIn();
    if (!signedIn) await repository.signOut();
    return pumpApp(tester, repository: repository, boards: boards);
  }

  Finder nav() => find.byType(FloatingNavBar);

  /// Top of the visible bar (the widget also holds the margin and inset).
  double navTop(WidgetTester tester) =>
      tester.getRect(nav()).bottom -
      _systemInset -
      FloatingNavBar.bottomMargin -
      FloatingNavBar.barHeight;

  Future<void> scrollToEnd(WidgetTester tester) async {
    await tester.fling(
      find.byType(ListView).first,
      const Offset(0, -3000),
      3000,
    );
    await tester.pumpAndSettle();
  }

  void expectAboveNav(WidgetTester tester, Finder finder) {
    expect(finder, findsOneWidget);
    expect(
      tester.getRect(finder).bottom,
      lessThanOrEqualTo(navTop(tester) - FloatingNavBar.contentGap + 0.5),
    );
  }

  group('home scrolls its last item fully above the floating nav', () {
    testWidgets('empty state', (tester) async {
      await pump(tester);
      await scrollToEnd(tester);
      expectAboveNav(
        tester,
        find.widgetWithText(FilledButton, 'ابدأ لوحتك الأولى'),
      );
    });

    testWidgets('a long list of boards', (tester) async {
      for (var i = 0; i < 9; i++) {
        boards.addBoard(
          title: 'لوحة $i',
          code: 'BRD${i}AB'.substring(0, 6),
          lastActivity: Duration(minutes: i + 1),
        );
      }
      await pump(tester);
      await scrollToEnd(tester);
      final tiles = find.byType(BoardTile);
      expect(tiles, findsNWidgets(9));
      expectAboveNav(tester, tiles.last);
    });

    testWidgets('guest prompt', (tester) async {
      await pump(tester, signedIn: false);
      await scrollToEnd(tester);
      expectAboveNav(tester, find.widgetWithText(FilledButton, 'إنشاء حساب'));
    });

    test('padding covers the bar, its margin, the inset and a gap', () {
      expect(FloatingNavBar.scrollPaddingFor(_systemInset), 68 + 12 + 48 + 24);
    });
  });

  group('task screens open above the shell', () {
    testWidgets('the create tab opens a full-screen route and keeps the '
        'selected tab', (tester) async {
      final container = await pump(tester);

      // From the profile tab.
      await tester.tap(find.bySemanticsLabel('حسابي').first);
      await tester.pumpAndSettle();
      expect(tester.widget<FloatingNavBar>(nav()).selectedIndex, 3);

      await tester.tap(find.bySemanticsLabel('إنشاء').first);
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.create);
      expect(find.byType(CreateBoardScreen), findsOneWidget);
      expect(nav(), findsNothing);

      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.profile);
      expect(tester.widget<FloatingNavBar>(nav()).selectedIndex, 3);

      // And from home.
      await tester.tap(find.bySemanticsLabel('الرئيسية').first);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('إنشاء').first);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(tester.widget<FloatingNavBar>(nav()).selectedIndex, 0);
    });

    testWidgets('create opened directly closes to home', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);
      expect(nav(), findsNothing);

      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(nav(), findsOneWidget);
    });

    for (final (route, button) in [
      (AppRoutes.create, 'إنشاء اللوحة'),
      (AppRoutes.join, 'انضمام'),
    ]) {
      testWidgets('$route pins its button above the system navigation', (
        tester,
      ) async {
        final container = await pump(tester);
        await goTo(tester, container, route);

        expect(nav(), findsNothing);
        final screen = tester.getRect(find.byType(TaskScaffold));
        final rect = tester.getRect(find.widgetWithText(FilledButton, button));
        expect(rect.bottom, screen.bottom - _systemInset - 16);
      });

      testWidgets('$route keeps its button above the keyboard', (tester) async {
        final container = await pump(tester);
        await goTo(tester, container, route);
        await tester.tap(find.byType(TextField).first);
        // A keyboard 300 high: the system inset is under it.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300 * _dpr);
        tester.view.padding = FakeViewPadding.zero;
        await tester.pumpAndSettle();

        final screen = tester.getRect(find.byType(TaskScaffold));
        final rect = tester.getRect(find.widgetWithText(FilledButton, button));
        expect(rect.bottom, screen.bottom - 300 - 16);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
