import 'dart:async';

import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/boards/presentation/quick_match_screen.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeBoardsRepository boards;

  setUp(() => boards = FakeBoardsRepository());

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    FakeAuthRepository? auth,
    List<String>? shared,
  }) => pumpApp(
    tester,
    repository: auth ?? FakeAuthRepository.signedIn(),
    boards: boards,
    shared: shared,
  );

  Finder filled(String text) => find.widgetWithText(FilledButton, text);

  /// Scrolls [finder] to the middle of the screen (clear of the floating
  /// nav bar) and taps it.
  Future<void> tapCentered(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  group('home', () {
    testWidgets('lists my active boards', (tester) async {
      boards.addBoard(
        title: 'رسومات الصيف',
        lastActivity: const Duration(hours: 3),
        boardMembers: [
          FakeBoardsRepository.me,
          FakeBoardsRepository.member('u2', 'ليلى'),
        ],
      );
      boards.addBoard(title: 'قطط في الفضاء', code: 'XYZ789');
      await pump(tester);

      expect(find.text('قطط في الفضاء'), findsOneWidget);
      expect(find.text('رسومات الصيف'), findsOneWidget);
      expect(find.text('عضوان'), findsOneWidget);
      expect(find.text('عضو واحد'), findsOneWidget);
      expect(find.text('قبل 5 دقائق'), findsOneWidget);
      expect(find.text('قبل 3 ساعات'), findsOneWidget);
      // Newest activity first.
      expect(
        tester.getTopRight(find.text('قطط في الفضاء')).dx,
        greaterThan(tester.getTopRight(find.text('رسومات الصيف')).dx),
      );
    });

    testWidgets('empty state offers to create a board', (tester) async {
      await pump(tester);

      expect(find.text('لا توجد لوحات نشطة بعد'), findsOneWidget);
      await tapCentered(tester, filled('ابدأ لوحتك الأولى'));
      await tester.pumpAndSettle();

      expect(find.text('نوع اللوحة'), findsOneWidget);
    });

    testWidgets('shows a placeholder while loading', (tester) async {
      final semantics = tester.ensureSemantics();
      boards.myBoardsGate = Completer<void>();
      boards.addBoard();
      await pump(tester);

      expect(find.bySemanticsLabel('جارٍ تحميل لوحاتك'), findsOneWidget);
      boards.myBoardsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('قطط في الفضاء'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('error state retries', (tester) async {
      boards.myBoardsFailure = BoardFailure.network;
      boards.addBoard();
      await pump(tester);

      expect(find.text('تعذّر تحميل لوحاتك.'), findsOneWidget);
      expect(
        find.text('لا يوجد اتصال. تحقّق من الإنترنت وحاول مرة أخرى.'),
        findsOneWidget,
      );

      boards.myBoardsFailure = null;
      await tapCentered(tester, filled('حاول مرة أخرى'));
      await tester.pumpAndSettle();
      expect(find.text('قطط في الفضاء'), findsOneWidget);
    });

    testWidgets('pull to refresh reloads the boards', (tester) async {
      await pump(tester);
      expect(boards.myBoardsCalls, 1);

      boards.addBoard(title: 'لوحة جديدة تمامًا');
      await tester.fling(
        find.text('ماذا سنرسم اليوم؟'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(boards.myBoardsCalls, 2);
      expect(find.text('لوحة جديدة تمامًا'), findsOneWidget);
    });

    testWidgets('a tile opens the room and back returns home', (tester) async {
      boards.addBoard();
      final container = await pump(tester);

      await tapCentered(tester, find.text('قطط في الفضاء'));
      await tester.pumpAndSettle();
      expect(find.text('ABC-234'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(find.text('ABC-234'), findsNothing);
    });
  });

  group('create', () {
    testWidgets('creates a board with the chosen settings', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);

      // A suggested title is filled in.
      final titleField = find.byType(TextFormField);
      expect(
        tester.widget<TextFormField>(titleField).controller!.text,
        isNotEmpty,
      );
      expect(
        find.text('الدردشة الصوتية متاحة في الغرف الخاصة فقط.'),
        findsOneWidget,
      );
      expect(
        find.text('تنتهي الغرف تلقائيًا بعد 7 أيام من عدم النشاط.'),
        findsOneWidget,
      );

      // Rounds are for challenges only.
      expect(find.text('وقت الجولة'), findsNothing);

      await tester.enterText(titleField, '  حديقة   الألوان ');
      await tapCentered(tester, find.text('2'));
      await tapCentered(tester, find.text('عامة'));
      await tester.pump();
      expect(
        find.text('يمكن لأي شخص الانضمام إليها عبر «انضمام عشوائي».'),
        findsOneWidget,
      );

      await tapCentered(tester, filled('إنشاء اللوحة'));
      await tester.pumpAndSettle();

      final call = boards.createCalls.single;
      expect(call.type, BoardType.free);
      expect(call.title, 'حديقة الألوان');
      expect(call.maxPlayers, 2);
      expect(call.visibility, BoardVisibility.public);
      expect(boards.createdChallenges.single, isNull);
      // The room opens, and the new board is on home afterwards.
      expect(find.byType(DrawingCanvas), findsOneWidget);
      expect(find.text('حديقة الألوان'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً، سارة'), findsOneWidget);
      expect(find.text('حديقة الألوان'), findsOneWidget);
    });

    testWidgets('a scrapbook is always private', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);

      // A choice made before for another type does not count.
      await tapCentered(tester, find.text('عامة'));
      await tester.pump();
      await tapCentered(tester, find.text('ذكريات'));
      await tester.pump();
      expect(find.text('عامة'), findsNothing);
      expect(
        find.text(
          'لوحات الذكريات خاصة دائمًا: لا ينضم إليها إلا من لديه الكود.',
        ),
        findsOneWidget,
      );

      await tapCentered(tester, filled('إنشاء اللوحة'));
      await tester.pumpAndSettle();
      final call = boards.createCalls.single;
      expect(call.type, BoardType.scrapbook);
      expect(call.visibility, BoardVisibility.private);
      expect(find.text('NEWC-DE22'), findsOneWidget);
    });

    testWidgets('a challenge has a mode and a time per round', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);

      await tapCentered(tester, find.text('تحدٍّ'));
      await tester.pump();
      // Public ones are fine: quick match finds them.
      expect(find.text('عامة'), findsOneWidget);
      await tapCentered(tester, find.text('مواجهة'));
      await tester.pump();
      await tapCentered(tester, find.text('15 دقيقة'));
      await tester.pump();

      await tapCentered(tester, filled('إنشاء اللوحة'));
      await tester.pump(const Duration(seconds: 1));
      expect(boards.createCalls.single.type, BoardType.challenge);
      final options = boards.createdChallenges.single!;
      expect(options.mode, ChallengeMode.versus);
      expect(options.minutes, 15);
    });

    testWidgets('requires a title', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);

      await tester.enterText(find.byType(TextFormField), '   ');
      await tapCentered(tester, filled('إنشاء اللوحة'));
      await tester.pumpAndSettle();

      expect(find.text('اكتب اسمًا للوحة.'), findsOneWidget);
      expect(boards.createCalls, isEmpty);
    });

    testWidgets('shows the board limit error', (tester) async {
      boards.createFailure = BoardFailure.tooManyBoards;
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);

      await tapCentered(tester, filled('إنشاء اللوحة'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'وصلت إلى الحد الأقصى للوحات النشطة (10). '
          'غادر إحدى لوحاتك لتنشئ لوحة جديدة.',
        ),
        findsOneWidget,
      );
      expect(find.text('نوع اللوحة'), findsOneWidget);
    });

    testWidgets('shuffle suggests another title', (tester) async {
      final container = await pump(tester);
      await goTo(tester, container, AppRoutes.create);
      final field = find.byType(TextFormField);
      final before = tester.widget<TextFormField>(field).controller!.text;

      await tester.tap(find.byTooltip('اقتراح اسم آخر'));
      await tester.pump();

      final after = tester.widget<TextFormField>(field).controller!.text;
      expect(after, isNotEmpty);
      expect(after, isNot(before));
    });
  });

  group('join by code', () {
    Future<void> openJoin(WidgetTester tester) async {
      await tester.tap(find.text('انضمام بكود'));
      await tester.pumpAndSettle();
    }

    testWidgets('normalizes the code and opens the room', (tester) async {
      boards.addBoard(
        code: 'ABC234',
        boardMembers: [
          FakeBoardsRepository.member('u2', 'ليلى', role: BoardRole.admin),
        ],
      );
      await pump(tester);
      await openJoin(tester);

      final joinButton = filled('انضمام');
      expect(tester.widget<FilledButton>(joinButton).onPressed, isNull);

      await tester.enterText(find.byType(TextField), ' abc-2 3');
      await tester.pump();
      expect(find.text('ABC23'), findsOneWidget);
      expect(tester.widget<FilledButton>(joinButton).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'abc-234');
      await tester.pump();
      await tester.tap(joinButton);
      await tester.pumpAndSettle();

      expect(boards.joinCalls, ['ABC234']);
      expect(find.byType(DrawingCanvas), findsOneWidget);

      // The join screen was replaced: back goes home.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً، سارة'), findsOneWidget);
      expect(find.text('قطط في الفضاء'), findsOneWidget);
    });

    testWidgets('takes 8-character codes, but not 7 characters', (
      tester,
    ) async {
      boards.addBoard(
        code: 'ABCD2345',
        boardMembers: [
          FakeBoardsRepository.member('u2', 'ليلى', role: BoardRole.admin),
        ],
      );
      await pump(tester);
      await openJoin(tester);
      final joinButton = filled('انضمام');

      await tester.enterText(find.byType(TextField), 'abcd-234');
      await tester.pump();
      expect(tester.widget<FilledButton>(joinButton).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'abcd-2345');
      await tester.pump();
      await tester.tap(joinButton);
      await tester.pumpAndSettle();
      expect(boards.joinCalls, ['ABCD2345']);
      expect(find.text('ABCD-2345'), findsOneWidget);
    });

    testWidgets('shows friendly errors', (tester) async {
      boards.joinFailure = BoardFailure.boardFull;
      await pump(tester);
      await openJoin(tester);

      await tester.enterText(find.byType(TextField), 'ABC234');
      await tester.pump();
      await tester.tap(filled('انضمام'));
      await tester.pumpAndSettle();

      expect(find.text('هذه اللوحة ممتلئة.'), findsOneWidget);

      // Editing the code clears the error.
      await tester.enterText(find.byType(TextField), 'ABC23');
      await tester.pump();
      expect(find.text('هذه اللوحة ممتلئة.'), findsNothing);
    });

    testWidgets('says how long to wait after too many codes', (tester) async {
      boards
        ..joinFailure = BoardFailure.tooManyAttempts
        ..joinRetryAfter = const Duration(minutes: 7, seconds: 12);
      await pump(tester);
      await openJoin(tester);

      await tester.enterText(find.byType(TextField), 'ABC234');
      await tester.pump();
      await tester.tap(filled('انضمام'));
      await tester.pumpAndSettle();

      expect(
        find.text('محاولات كثيرة غير ناجحة. حاول مرة أخرى بعد 8 دقائق.'),
        findsOneWidget,
      );
    });

    testWidgets('pastes the code out of an invitation', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? {'text': 'انضم إليّ في لوحة «قطط» على غرف الرسم! الكود: HJK-456'}
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pump(tester);
      await openJoin(tester);

      await tester.tap(find.text('لصق'));
      await tester.pumpAndSettle();

      expect(find.text('HJK456'), findsOneWidget);
    });
  });

  group('quick match', () {
    Future<void> startQuickMatch(WidgetTester tester) async {
      await tester.tap(find.text('انضمام عشوائي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('نبحث لك عن غرفة…'), findsOneWidget);
      await tester.pump(QuickMatchScreen.minimumSearchTime);
      await tester.pumpAndSettle();
    }

    testWidgets('finds a room and opens it', (tester) async {
      final board = boards.addBoard(
        title: 'وحوش لطيفة',
        visibility: BoardVisibility.public,
        boardMembers: [
          FakeBoardsRepository.member('u2', 'ليلى', role: BoardRole.admin),
        ],
      );
      boards.quickMatchBoardId = board.id;
      await pump(tester);

      await startQuickMatch(tester);

      expect(boards.quickMatchCalls, 1);
      expect(find.text('وحوش لطيفة'), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsOneWidget);
    });

    testWidgets('nothing free: offers to create a public board', (
      tester,
    ) async {
      await pump(tester);

      await startQuickMatch(tester);

      expect(find.text('لا توجد غرف عامة متاحة الآن'), findsOneWidget);
      await tester.tap(filled('إنشاء لوحة عامة'));
      await tester.pumpAndSettle();

      expect(find.text('نوع اللوحة'), findsOneWidget);
      expect(
        find.text('يمكن لأي شخص الانضمام إليها عبر «انضمام عشوائي».'),
        findsOneWidget,
      );
    });

    testWidgets('other errors can be retried', (tester) async {
      boards.quickMatchFailure = BoardFailure.network;
      await pump(tester);

      await startQuickMatch(tester);
      expect(
        find.text('لا يوجد اتصال. تحقّق من الإنترنت وحاول مرة أخرى.'),
        findsOneWidget,
      );

      boards.quickMatchFailure = null;
      await tester.tap(filled('حاول مرة أخرى'));
      await tester.pump();
      await tester.pump(QuickMatchScreen.minimumSearchTime);
      await tester.pumpAndSettle();

      expect(boards.quickMatchCalls, 2);
      expect(find.text('لا توجد غرف عامة متاحة الآن'), findsOneWidget);
    });
  });

  group('room', () {
    Future<void> openRoom(
      WidgetTester tester,
      ProviderContainer container,
      String boardId,
    ) => goTo(tester, container, AppRoutes.boardPath(boardId));

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('خيارات اللوحة'));
      await tester.pumpAndSettle();
    }

    final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);

    testWidgets('shows the board, its code and members', (tester) async {
      final semantics = tester.ensureSemantics();
      final board = boards.addBoard(
        boardMembers: [FakeBoardsRepository.me, laila],
      );
      final container = await pump(tester);
      await openRoom(tester, container, board.id);

      expect(find.text('قطط في الفضاء'), findsOneWidget);
      // A private room: voice takes the place of the seats.
      expect(find.text('2 من 4'), findsNothing);
      expect(find.text('انضم إلى الصوت'), findsOneWidget);
      expect(find.text('ABC-234'), findsOneWidget);
      // The user is in the room; Laila is not (no one plays her here).
      expect(find.bySemanticsLabel('سارة، مشرف، في الغرفة'), findsOneWidget);
      expect(find.bySemanticsLabel('ليلى، ليس في الغرفة'), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('copies and shares the code', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final shared = <String>[];
      final board = boards.addBoard();
      final container = await pump(tester, shared: shared);
      await openRoom(tester, container, board.id);

      // The code chip in the top bar copies it.
      await tester.tap(find.text('ABC-234'));
      await tester.pumpAndSettle();
      expect(copied, ['ABC234']);
      expect(find.text('نُسخ الكود.'), findsOneWidget);

      await openMenu(tester);
      await tester.tap(find.text('مشاركة'));
      await tester.pumpAndSettle();
      expect(shared, [
        'انضم إليّ في لوحة «قطط في الفضاء» على غرف الرسم! الكود: ABC-234',
      ]);
    });

    testWidgets('share text follows the language', (tester) async {
      final shared = <String>[];
      final board = boards.addBoard(title: 'Cats in space');
      final container = await pump(tester, shared: shared);
      container.read(localeProvider.notifier).setLocale(AppLocales.english);
      await openRoom(tester, container, board.id);

      await tester.tap(find.byTooltip('Board options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(shared, [
        'Join me on “Cats in space” in Doodle Rooms! Code: ABC-234',
      ]);
    });

    testWidgets('admins can manage members; members cannot', (tester) async {
      final adminBoard = boards.addBoard(
        boardMembers: [FakeBoardsRepository.me, laila],
      );
      final memberBoard = boards.addBoard(
        code: 'XYZ789',
        title: 'لوحة ليلى',
        boardMembers: [
          FakeBoardsRepository.member('u2', 'ليلى', role: BoardRole.admin),
          FakeBoardsRepository.member('user-1', 'سارة'),
        ],
      );
      final container = await pump(tester);

      await openRoom(tester, container, adminBoard.id);
      await openMenu(tester);
      expect(find.text('إدارة الأعضاء'), findsOneWidget);
      expect(find.text('مغادرة اللوحة'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await openRoom(tester, container, memberBoard.id);
      await openMenu(tester);
      expect(find.text('إدارة الأعضاء'), findsNothing);
      expect(find.text('مغادرة اللوحة'), findsOneWidget);
    });

    testWidgets('admins promote and remove members after confirming', (
      tester,
    ) async {
      final omar = FakeBoardsRepository.member('u3', 'عمر');
      final board = boards.addBoard(
        boardMembers: [FakeBoardsRepository.me, laila, omar],
      );
      final container = await pump(tester);
      await openRoom(tester, container, board.id);
      await openMenu(tester);
      await tester.tap(find.text('إدارة الأعضاء'));
      await tester.pumpAndSettle();

      // No actions on yourself.
      expect(find.byTooltip('خيارات سارة'), findsNothing);

      await tester.tap(find.byTooltip('خيارات ليلى'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تعيين مشرفًا'));
      await tester.pumpAndSettle();
      expect(find.text('تعيين ليلى مشرفًا؟'), findsOneWidget);
      await tester.tap(filled('تعيين'));
      await tester.pumpAndSettle();
      expect(boards.promoteCalls, ['u2']);
      expect(find.text('مشرف'), findsNWidgets(2));

      // Cancelling a removal does nothing.
      await tester.tap(find.byTooltip('خيارات عمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إزالة من اللوحة'));
      await tester.pumpAndSettle();
      expect(find.text('إزالة عمر؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(boards.removeCalls, isEmpty);

      await tester.tap(find.byTooltip('خيارات عمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إزالة من اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(filled('إزالة'));
      await tester.pumpAndSettle();
      expect(boards.removeCalls, ['u3']);
      expect(find.byTooltip('خيارات عمر'), findsNothing);
    });

    testWidgets('member action errors show in the sheet', (tester) async {
      boards.memberActionFailure = BoardFailure.memberNotFound;
      final board = boards.addBoard(
        boardMembers: [FakeBoardsRepository.me, laila],
      );
      final container = await pump(tester);
      await openRoom(tester, container, board.id);
      await openMenu(tester);
      await tester.tap(find.text('إدارة الأعضاء'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('خيارات ليلى'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إزالة من اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(filled('إزالة'));
      await tester.pumpAndSettle();

      expect(find.text('هذا العضو لم يعد في اللوحة.'), findsOneWidget);
    });

    testWidgets('leaving asks first, then returns home', (tester) async {
      final board = boards.addBoard(
        boardMembers: [FakeBoardsRepository.me, laila],
      );
      final container = await pump(tester);
      await openRoom(tester, container, board.id);

      await openMenu(tester);
      await tester.tap(find.text('مغادرة اللوحة'));
      await tester.pumpAndSettle();
      expect(find.text('مغادرة هذه اللوحة؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(boards.leaveCalls, isEmpty);

      await openMenu(tester);
      await tester.tap(find.text('مغادرة اللوحة'));
      await tester.pumpAndSettle();
      await tester.tap(filled('مغادرة'));
      await tester.pumpAndSettle();

      expect(boards.leaveCalls, [board.id]);
      expect(find.text('أهلاً، سارة'), findsOneWidget);
      expect(find.text('لا توجد لوحات نشطة بعد'), findsOneWidget);
    });

    testWidgets('a board you are not in cannot be opened', (tester) async {
      final container = await pump(tester);
      await openRoom(tester, container, 'missing');

      expect(
        find.text('هذه اللوحة غير موجودة، أو لم تعد عضوًا فيها.'),
        findsOneWidget,
      );
      await tester.tap(filled('العودة إلى الرئيسية'));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً، سارة'), findsOneWidget);
    });

    testWidgets('guests are sent to sign up first', (tester) async {
      final board = boards.addBoard();
      final container = await pump(tester, auth: FakeAuthRepository());

      await openRoom(tester, container, board.id);

      expect(find.text('المتابعة كضيف'), findsOneWidget);
      expect(find.byType(DrawingCanvas), findsNothing);
      expect(boards.myBoardsCalls, 0);
    });
  });
}
