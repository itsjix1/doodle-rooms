import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/widgets/coach_marks.dart';
import 'package:doodle_rooms/features/boards/data/room_tips_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/memory_room_tips_store.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeBoardsRepository boards;
  late MemoryRoomTipsStore tips;
  late String boardId;

  const codeTip = 'شارك الكود لدعوة أصدقائك';
  const toolsTip = 'اختر أداتك ولونك وارسم';
  const saveTip = 'احفظ رسمك ليبقى في اللوحة؛ غير المحفوظ يبقى مسودة';
  const menuTip = 'من هنا تصوّتون لإنهاء اللوحة';

  setUp(() {
    boards = FakeBoardsRepository();
    tips = MemoryRoomTipsStore();
    boardId = boards.addBoard().id;
  });

  Future<ProviderContainer> pump(WidgetTester tester) => pumpApp(
    tester,
    repository: FakeAuthRepository.signedIn(),
    boards: boards,
    tips: tips,
  );

  Future<void> openRoom(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> leaveRoom(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the four tips once per user, each with a spotlight', (
    tester,
  ) async {
    final container = await pump(tester);
    await openRoom(tester, container);

    expect(find.byType(CoachMarks), findsOneWidget);
    for (final (tip, next) in [
      (codeTip, 'التالي'),
      (toolsTip, 'التالي'),
      (saveTip, 'التالي'),
      (menuTip, 'فهمت'),
    ]) {
      expect(find.text(tip), findsOneWidget);
      await tapText(tester, next);
    }
    expect(find.byType(CoachMarks), findsNothing);
    expect(tips.seen, {'user-1'});
    expect(roomTipsKey('user-1'), contains('user-1'));

    // Another visit, or another room: no tips.
    await leaveRoom(tester);
    await openRoom(tester, container);
    expect(find.byType(CoachMarks), findsNothing);
  });

  testWidgets('a tap outside the card does not dismiss the tips', (
    tester,
  ) async {
    final container = await pump(tester);
    await openRoom(tester, container);

    await tester.tapAt(const Offset(180, 500));
    await tester.pumpAndSettle();
    expect(find.text(codeTip), findsOneWidget);
    expect(tips.seen, isEmpty);
  });

  testWidgets('skip closes the tips for good', (tester) async {
    final container = await pump(tester);
    await openRoom(tester, container);

    await tapText(tester, 'التالي');
    await tapText(tester, 'تخطّي');
    expect(find.byType(CoachMarks), findsNothing);
    expect(tips.seen, {'user-1'});

    await leaveRoom(tester);
    await openRoom(tester, container);
    expect(find.byType(CoachMarks), findsNothing);
  });

  testWidgets('a user who saw them does not get them; the menu replays', (
    tester,
  ) async {
    tips.seen.add('user-1');
    final container = await pump(tester);
    await openRoom(tester, container);
    expect(find.byType(CoachMarks), findsNothing);

    await tester.tap(find.byTooltip('خيارات اللوحة'));
    await tester.pumpAndSettle();
    await tapText(tester, 'عرض التلميحات');

    expect(find.text(codeTip), findsOneWidget);
    await tapText(tester, 'تخطّي');
    expect(find.byType(CoachMarks), findsNothing);
  });

  testWidgets('not shown on a finished board', (tester) async {
    boards.finishBoard(boardId);
    final container = await pump(tester);
    await openRoom(tester, container);

    expect(find.text('انتهت هذه اللوحة'), findsOneWidget);
    expect(find.byType(CoachMarks), findsNothing);
    expect(tips.seen, isEmpty);
  });

  testWidgets('English copy, and system back closes the tips', (tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      tips: tips,
      locale: const Locale('en'),
    );
    await openRoom(tester, container);

    expect(find.text('Share the code to invite your friends'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CoachMarks), findsNothing);
    expect(currentLocation(container), AppRoutes.boardPath(boardId));
  });
}
