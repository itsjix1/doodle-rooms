import 'dart:async';

import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeBoardsRepository boards;
  late FakeStrokesRepository strokes;
  late MemoryDraftStore drafts;
  late String boardId;
  late String draft;

  setUp(() {
    boards = FakeBoardsRepository();
    strokes = FakeStrokesRepository();
    drafts = MemoryDraftStore();
    boardId = boards.addBoard().id;
    draft = draftKey(userId: 'user-1', boardId: boardId);
  });

  /// Opens the room from home (so back returns there).
  Future<ProviderContainer> openRoom(
    WidgetTester tester, {
    bool settle = true,
  }) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      strokes: strokes,
      drafts: drafts,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
    return container;
  }

  Finder canvas() => find.byType(DrawingCanvas);

  Future<void> drawLine(WidgetTester tester, {Offset offset = Offset.zero}) =>
      tester
          .dragFrom(tester.getCenter(canvas()) + offset, const Offset(80, 40))
          .then((_) => tester.pump());

  Finder saveButton() => find.widgetWithText(FilledButton, 'حفظ');

  Finder badge(String count) =>
      find.descendant(of: find.byType(Stack), matching: find.text(count));

  testWidgets('drawing adds unsaved strokes to the save badge', (tester) async {
    final semantics = tester.ensureSemantics();
    await openRoom(tester);

    expect(
      tester.widget<FilledButton>(saveButton()).onPressed,
      isNull,
      reason: 'nothing to save yet',
    );
    await drawLine(tester);
    await drawLine(tester, offset: const Offset(0, 60));

    expect(badge('2'), findsOneWidget);
    expect(find.bySemanticsLabel('حفظ، خطّان غير محفوظين'), findsOneWidget);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
    semantics.dispose();
  });

  testWidgets('saving sends the strokes and clears the badge', (tester) async {
    await openRoom(tester);
    await drawLine(tester);

    await tester.tap(saveButton());
    await tester.pumpAndSettle();

    expect(strokes.saved(boardId), hasLength(1));
    expect(find.text('تم الحفظ.'), findsOneWidget);
    expect(badge('1'), findsNothing);
    expect(drafts.drafts[draft], isNull);
  });

  testWidgets('a network failure keeps the drawing and says so', (
    tester,
  ) async {
    strokes.saveFailures.add(BoardFailure.network);
    await openRoom(tester);
    await drawLine(tester);

    await tester.tap(saveButton());
    await tester.pumpAndSettle();

    expect(
      find.text('تعذّر الحفظ لعدم وجود اتصال. رسمك ما زال هنا، حاول مرة أخرى.'),
      findsOneWidget,
    );
    expect(badge('1'), findsOneWidget);

    // Trying again works and does not duplicate anything.
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(strokes.saved(boardId), hasLength(1));
    expect(badge('1'), findsNothing);
  });

  testWidgets('the board stroke limit has its own message', (tester) async {
    strokes.saveFailures.add(BoardFailure.strokeLimit);
    await openRoom(tester);
    await drawLine(tester);
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(
      find.text('امتلأت هذه اللوحة بالرسومات ولا تتّسع للمزيد.'),
      findsOneWidget,
    );
  });

  testWidgets('shows a light loading state, then the canvas', (tester) async {
    strokes
      ..seed(boardId, [
        Stroke(
          id: 'saved-1',
          tool: StrokeTool.pen,
          color: const Color(0xFF1E1E24),
          width: 6,
          points: const [10, 10, 500, 500],
        ),
      ])
      ..gate = Completer<void>();
    await openRoom(tester, settle: false);

    expect(find.text('جارٍ تحميل الرسم…'), findsOneWidget);
    expect(canvas(), findsNothing);

    strokes.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('جارٍ تحميل الرسم…'), findsNothing);
    expect(canvas(), findsOneWidget);
    // Saved strokes are not unsaved.
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('a loading error can be retried', (tester) async {
    strokes.fetchFailure = BoardFailure.network;
    await openRoom(tester);
    expect(find.text('تعذّر تحميل الرسم.'), findsOneWidget);

    strokes.fetchFailure = null;
    await tester.tap(find.widgetWithText(FilledButton, 'حاول مرة أخرى'));
    await tester.pumpAndSettle();
    expect(canvas(), findsOneWidget);
  });

  testWidgets('two fingers pan and zoom without drawing', (tester) async {
    await openRoom(tester);
    final center = tester.getCenter(canvas());

    final first = await tester.startGesture(
      center - const Offset(40, 0),
      pointer: 7,
    );
    await tester.pump(const Duration(milliseconds: 30));
    final second = await tester.startGesture(
      center + const Offset(40, 0),
      pointer: 8,
    );
    for (var i = 0; i < 5; i++) {
      await first.moveBy(const Offset(-15, 0));
      await second.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await first.up();
    await second.up();
    await tester.pump();

    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('undo and redo', (tester) async {
    await openRoom(tester);
    final undo = find.bySemanticsLabel('تراجع');
    final redo = find.bySemanticsLabel('إعادة');

    await drawLine(tester);
    await drawLine(tester, offset: const Offset(0, 60));
    expect(badge('2'), findsOneWidget);

    await tester.tap(undo);
    await tester.pump();
    expect(badge('1'), findsOneWidget);

    await tester.tap(redo);
    await tester.pump();
    expect(badge('2'), findsOneWidget);

    // Saved strokes cannot be undone.
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    await tester.tap(undo);
    await tester.pump();
    expect(strokes.saved(boardId), hasLength(2));
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('tools, colours and size go into the strokes', (tester) async {
    await openRoom(tester);

    await tester.tap(find.bySemanticsLabel('قلم تظليل'));
    await tester.tap(find.bySemanticsLabel('وردي'));
    await tester.pump();
    // Picking a colour keeps the marker.
    await drawLine(tester);

    await tester.tap(find.bySemanticsLabel('ممحاة'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('حجم الفرشاة'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-1000, 0));
    await tester.pumpAndSettle();
    // Tapping elsewhere closes the size popover.
    await tester.tapAt(const Offset(20, 120));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    await drawLine(tester, offset: const Offset(0, 60));

    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    final saved = strokes.saved(boardId);
    expect(saved[0].tool, StrokeTool.marker);
    expect(colorToHex(saved[0].color), '#F07C9B');
    expect(saved[1].tool, StrokeTool.eraser);
    // Dragged all the way left: in Arabic that is the largest size.
    expect(saved[1].width, 80);
  });

  testWidgets('a custom colour from the picker', (tester) async {
    await openRoom(tester);
    await tester.tap(find.bySemanticsLabel('لون مخصص'));
    await tester.pumpAndSettle();
    expect(find.text('اختر لونًا'), findsOneWidget);

    // Pick a bright colour in the middle of the hue bar and the square.
    await tester.tap(find.bySemanticsLabel('درجة اللون'));
    await tester.tapAt(
      tester.getTopRight(find.bySemanticsLabel('السطوع والتشبع')) +
          const Offset(-5, 5),
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'تم'));
    await tester.pumpAndSettle();

    await drawLine(tester);
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    final color = strokes.saved(boardId).single.color;
    expect(color, isNot(const Color(0xFF1E1E24)));
  });

  group('drafts', () {
    testWidgets('a draft is restored with a banner', (tester) async {
      drafts.drafts[draft] = [
        Stroke(
          id: 'draft-1',
          tool: StrokeTool.pen,
          color: const Color(0xFF2F7A68),
          width: 6,
          points: const [100, 100, 300, 300],
        ),
      ];
      await openRoom(tester);

      expect(find.text('مسودة غير محفوظة'), findsOneWidget);
      expect(badge('1'), findsOneWidget);

      await tester.tap(find.byTooltip('إخفاء'));
      await tester.pump();
      expect(find.text('مسودة غير محفوظة'), findsNothing);
      // Still unsaved.
      expect(badge('1'), findsOneWidget);
    });

    testWidgets('strokes are kept as a draft while drawing', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(drafts.drafts[draft], hasLength(1));
    });
  });

  group('leaving with unsaved strokes', () {
    Future<void> leave(WidgetTester tester) async {
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    bool atHome() => find.text('أهلاً، سارة').evaluate().isNotEmpty;

    testWidgets('leaving with nothing unsaved asks nothing', (tester) async {
      await openRoom(tester);
      await leave(tester);
      expect(find.text('لديك رسم غير محفوظ'), findsNothing);
      expect(atHome(), isTrue);
    });

    testWidgets('save, then leave', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await leave(tester);

      expect(find.text('لديك رسم غير محفوظ'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ').last);
      await tester.pumpAndSettle();

      expect(strokes.saved(boardId), hasLength(1));
      expect(atHome(), isTrue);
      expect(drafts.drafts[draft], isNull);
    });

    testWidgets('a failed save keeps you in the room', (tester) async {
      strokes.saveFailures.add(BoardFailure.network);
      await openRoom(tester);
      await drawLine(tester);
      await leave(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ').last);
      await tester.pumpAndSettle();

      expect(atHome(), isFalse);
      expect(canvas(), findsOneWidget);
      expect(badge('1'), findsOneWidget);
    });

    testWidgets('keep as draft, then find it again', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await leave(tester);
      await tester.tap(find.text('الاحتفاظ كمسودة'));
      await tester.pumpAndSettle();

      expect(atHome(), isTrue);
      expect(strokes.saved(boardId), isEmpty);
      expect(drafts.drafts[draft], hasLength(1));

      // Back in the room, the draft is there.
      final tile = find.text('قطط في الفضاء');
      await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('مسودة غير محفوظة'), findsOneWidget);
      expect(badge('1'), findsOneWidget);
    });

    testWidgets('discard throws the strokes away', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(drafts.drafts[draft], hasLength(1));

      await leave(tester);
      await tester.tap(find.text('تجاهل'));
      await tester.pumpAndSettle();

      expect(atHome(), isTrue);
      expect(drafts.drafts[draft], isNull);
      expect(strokes.saved(boardId), isEmpty);
    });

    testWidgets('dismissing the dialog stays in the room', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await leave(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(atHome(), isFalse);
      expect(badge('1'), findsOneWidget);
    });

    testWidgets('system back asks too', (tester) async {
      await openRoom(tester);
      await drawLine(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('لديك رسم غير محفوظ'), findsOneWidget);
    });

    testWidgets('the dialog follows the language', (tester) async {
      final container = await openRoom(tester);
      container.read(localeProvider.notifier).setLocale(AppLocales.english);
      await tester.pumpAndSettle();
      await drawLine(tester);
      await leave(tester);
      expect(find.text('You have an unsaved drawing'), findsOneWidget);
      expect(find.text('Keep as draft'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
    });
  });
}
