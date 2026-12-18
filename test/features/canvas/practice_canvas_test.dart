import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/widgets/floating_nav_bar.dart';
import 'package:doodle_rooms/features/auth/presentation/account_gate.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/presentation/canvas_tools.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/practice_canvas_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/pump_app.dart';

/// Records every call made on it, and fails it.
class _Spy {
  final List<Symbol> calls = [];

  Object? record(Invocation invocation) {
    calls.add(invocation.memberName);
    return Future<Never>.error(StateError('practice called a repository'));
  }
}

class _SpyBoards extends _Spy implements BoardsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => record(invocation);
}

class _SpyStrokes extends _Spy implements StrokesRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => record(invocation);
}

class _SpyDrafts extends _Spy implements DraftStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => record(invocation);
}

void main() {
  late _SpyBoards boards;
  late _SpyStrokes strokes;
  late _SpyDrafts drafts;
  late FakeRealtimeHub realtime;

  setUp(() {
    boards = _SpyBoards();
    strokes = _SpyStrokes();
    drafts = _SpyDrafts();
    realtime = FakeRealtimeHub();
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    bool signedIn = false,
    Locale? locale,
  }) async {
    final repository = FakeAuthRepository.signedIn();
    if (!signedIn) await repository.signOut();
    return pumpApp(
      tester,
      repository: repository,
      boards: boards,
      strokes: strokes,
      drafts: drafts,
      realtime: realtime,
      locale: locale,
    );
  }

  Future<void> openFromHome(WidgetTester tester) async {
    final card = find.text('لوحة تجربة');
    await tester.scrollUntilVisible(card, 200);
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  Future<void> drawLine(WidgetTester tester, {Offset offset = Offset.zero}) =>
      tester
          .dragFrom(
            tester.getCenter(find.byType(DrawingCanvas)) + offset,
            const Offset(80, 40),
          )
          .then((_) => tester.pump());

  Finder clearButton() => find.ancestor(
    of: find.byTooltip('مسح'),
    matching: find.byType(IconButton),
  );

  bool clearEnabled(WidgetTester tester) =>
      tester.widget<IconButton>(clearButton()).onPressed != null;

  testWidgets('a guest draws with every tool and nothing is sent or kept', (
    tester,
  ) async {
    final container = await pump(tester);
    await openFromHome(tester);

    expect(currentLocation(container), AppRoutes.practice);
    expect(find.byType(PracticeCanvasScreen), findsOneWidget);
    expect(find.byType(CanvasTools), findsOneWidget);
    expect(find.byType(FloatingNavBar), findsNothing, reason: 'full screen');
    expect(find.text('أعجبتك؟ سجّل لترسم مع أصدقائك'), findsOneWidget);
    expect(clearEnabled(tester), isFalse);

    await drawLine(tester);
    await tester.tap(find.bySemanticsLabel('قلم تظليل'));
    await drawLine(tester, offset: const Offset(0, 60));
    await tester.tap(find.bySemanticsLabel('ممحاة'));
    await drawLine(tester, offset: const Offset(0, 30));
    await tester.tap(find.bySemanticsLabel('تراجع'));
    await tester.tap(find.bySemanticsLabel('إعادة'));
    await tester.pumpAndSettle();
    expect(clearEnabled(tester), isTrue);

    // Clearing asks first.
    await tester.tap(clearButton());
    await tester.pumpAndSettle();
    expect(find.text('مسح اللوحة؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(clearEnabled(tester), isTrue);

    await tester.tap(clearButton());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مسح'));
    await tester.pumpAndSettle();
    expect(clearEnabled(tester), isFalse);

    await drawLine(tester);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مغادرة'));
    await tester.pumpAndSettle();
    expect(currentLocation(container), AppRoutes.home);

    expect(boards.calls, isEmpty);
    expect(strokes.calls, isEmpty);
    expect(drafts.calls, isEmpty);
    expect(realtime.channels, isEmpty);
    expect(realtime.sent, isEmpty);
  });

  testWidgets('leaving with ink asks first; without ink it just closes', (
    tester,
  ) async {
    final container = await pump(tester);
    await openFromHome(tester);

    // Nothing drawn: closes straight away.
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(currentLocation(container), AppRoutes.home);

    await openFromHome(tester);
    await drawLine(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('سيُمسح رسمك.'), findsOneWidget);

    // Staying keeps the drawing.
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(currentLocation(container), AppRoutes.practice);
    expect(clearEnabled(tester), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مغادرة'));
    await tester.pumpAndSettle();
    expect(currentLocation(container), AppRoutes.home);
    expect(find.byType(FloatingNavBar), findsOneWidget);
  });

  testWidgets('the guest banner opens the account gate and returns home', (
    tester,
  ) async {
    final container = await pump(tester);
    await openFromHome(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'سجّل'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountGateSheet), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(
      currentLocation(container),
      AppRoutes.withReturn(AppRoutes.signUp, AppRoutes.home),
    );
  });

  testWidgets('signing up with ink on the canvas asks first', (tester) async {
    await pump(tester);
    await openFromHome(tester);
    await drawLine(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'سجّل'));
    await tester.pumpAndSettle();
    expect(find.text('سيُمسح رسمك.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountGateSheet), findsNothing);
  });

  testWidgets('signed-in users get no banner', (tester) async {
    final container = await pump(tester, signedIn: true);
    // Home asked the (spy) repository for the boards; the canvas must not
    // ask for anything more.
    final before = boards.calls.length;
    await goTo(tester, container, AppRoutes.practice);

    expect(find.byType(PracticeCanvasScreen), findsOneWidget);
    expect(find.byType(PracticeGuestBanner), findsNothing);
    await drawLine(tester);
    expect(boards.calls.length, before);
    expect(strokes.calls, isEmpty);
    expect(drafts.calls, isEmpty);
    expect(realtime.channels, isEmpty);
  });

  testWidgets('English copy', (tester) async {
    final container = await pump(tester, locale: const Locale('en'));
    await goTo(tester, container, AppRoutes.practice);

    expect(find.text('Practice canvas'), findsOneWidget);
    expect(find.text('Like it? Sign up to draw with friends'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign up'), findsOneWidget);
  });
}
