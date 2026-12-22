import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/board_room_screen.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/ideas/data/daily_idea_repository.dart';
import 'package:doodle_rooms/features/ideas/domain/daily_idea.dart';
import 'package:doodle_rooms/features/ideas/presentation/idea_widgets.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_ideas.dart';
import '../../helpers/mock_rpc.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('the title of its board', () {
    String title(String text) => DailyIdea(
      day: '2026-12-22',
      text: Bilingual(text, text),
    ).boardTitle('en');

    test('is a short idea as it is', () {
      expect(catIdea.boardTitle('ar'), 'قطة تقرأ');
      expect(catIdea.boardTitle('en'), 'A cat reading');
      expect(title('x' * 40), 'x' * 40);
    });

    test('has the first words of a long one', () {
      expect(
        ghostIdea.boardTitle('en'),
        'A ghost in a wool hat holding a warm…',
      );
      expect(title('${'word, ' * 9}end'), endsWith('word…'));
    });

    test('always fits, also without spaces and with emoji', () {
      for (final text in ['x' * 90, '👻' * 60, 'a ${'👻' * 60}']) {
        final result = title(text);
        expect(result.runes.length, inInclusiveRange(1, 40), reason: text);
      }
    });
  });

  group('SupabaseDailyIdeaRepository', () {
    final answers = jsonDecode(
      File('test/features/ideas/server_answers.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    late MockRpc rpc;
    late SupabaseDailyIdeaRepository repository;

    setUp(() {
      rpc = MockRpc();
      repository = SupabaseDailyIdeaRepository(rpc.client);
    });

    test('reads the idea of today, and that there is none', () async {
      rpc.answer = answers['today'];
      final idea = (await repository.today())!;
      expect(idea.day, '2026-12-22');
      expect(idea.mood, PromptMood.eerie);
      expect(idea.text.ar, ghostIdea.text.ar);
      expect(idea.text.en, ghostIdea.text.en);
      expect(rpc.calls.single.function, 'get_daily_idea');

      rpc.answer = null;
      expect(await repository.today(), isNull);
    });

    test('opens a board with it, and reads it from the board', () async {
      rpc.answer = answers['board'];
      final board = await repository.createBoard(
        idea: ghostIdea,
        title: 'Ghost',
        maxPlayers: 3,
        visibility: BoardVisibility.public,
      );
      expect(board.type, BoardType.free);
      expect(rpc.calls.single.function, 'create_idea_board');
      expect(rpc.calls.single.params, {
        'p_day': '2026-12-22',
        'p_title': 'Ghost',
        'p_max_players': 3,
        'p_visibility': 'public',
      });

      rpc.answer = answers['ofBoard'];
      expect((await repository.ideaOfBoard('b1'))!.text.en, ghostIdea.text.en);
      expect(rpc.calls.last.params, {'p_board_id': 'b1'});
    });

    test('says when the idea is too old', () async {
      rpc.fail('idea_not_available');
      await expectLater(
        repository.createBoard(
          idea: ghostIdea,
          title: 'Ghost',
          maxPlayers: 2,
          visibility: BoardVisibility.private,
        ),
        throwsA(
          isA<BoardFailureException>().having(
            (e) => e.failure,
            'failure',
            BoardFailure.ideaNotAvailable,
          ),
        ),
      );
    });
  });

  group('on Home', () {
    late FakeBoardsRepository boards;
    late FakeDailyIdeaRepository ideas;
    late MemoryDismissedIdeaStore dismissed;

    setUp(() {
      boards = FakeBoardsRepository();
      ideas = FakeDailyIdeaRepository(ghostIdea);
      dismissed = MemoryDismissedIdeaStore();
    });

    Future<ProviderContainer> open(
      WidgetTester tester, {
      bool guest = false,
      Locale locale = const Locale('en'),
    }) => pumpApp(
      tester,
      repository: guest ? FakeAuthRepository() : FakeAuthRepository.signedIn(),
      boards: boards,
      ideas: ideas,
      dismissedIdeas: dismissed,
      locale: locale,
    );

    Future<void> resume(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('shows the idea', (tester) async {
      await open(tester);
      expect(find.text('Idea of the day'), findsOneWidget);
      expect(find.text(ghostIdea.text.en), findsOneWidget);
      expect(find.text('Cute & eerie 👻'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in Arabic', (tester) async {
      await open(tester, locale: const Locale('ar'));
      expect(find.text('فكرة اليوم'), findsOneWidget);
      expect(find.text(ghostIdea.text.ar), findsOneWidget);
      expect(find.text('ارسمها وحدك'), findsOneWidget);
      expect(find.text('ارسمها مع غيرك'), findsOneWidget);
    });

    testWidgets('has no card for guests, without an idea or after an error', (
      tester,
    ) async {
      await open(tester, guest: true);
      expect(find.text('Idea of the day'), findsNothing);
      expect(ideas.todayCalls, 0);

      ideas.idea = null;
      await open(tester);
      expect(find.text('Idea of the day'), findsNothing);

      ideas
        ..idea = ghostIdea
        ..readFailure = BoardFailure.unknown;
      await open(tester);
      expect(find.text('Idea of the day'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a dismissed idea stays away until there is another one', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byTooltip('Hide this idea'));
      await tester.pumpAndSettle();
      expect(find.text('Idea of the day'), findsNothing);
      expect(dismissed.days, {'user-1': '2026-12-22'});

      await resume(tester);
      expect(find.text('Idea of the day'), findsNothing);

      ideas.idea = catIdea;
      await resume(tester);
      expect(find.text('A cat reading'), findsOneWidget);
    });

    testWidgets('it is still dismissed when the app starts again', (
      tester,
    ) async {
      dismissed.days['user-1'] = ghostIdea.day;
      await open(tester);
      expect(find.text('Idea of the day'), findsNothing);
    });

    testWidgets('alone opens a private board at once, with the idea', (
      tester,
    ) async {
      final container = await open(tester);
      await tester.tap(find.text('Draw it alone'));
      await tester.pumpAndSettle();
      expect(boards.createCalls, [
        (
          type: BoardType.free,
          title: 'A ghost in a wool hat holding a warm…',
          maxPlayers: 2,
          visibility: BoardVisibility.private,
        ),
      ]);
      expect(find.byType(BoardRoomScreen), findsOneWidget);
      expect(currentLocation(container), startsWith(AppRoutes.board));
      expect(
        find.descendant(
          of: find.byType(BoardIdeaBar),
          matching: find.text(ghostIdea.text.en),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an idea that is too old is explained and replaced', (
      tester,
    ) async {
      await open(tester);
      ideas
        ..createFailure = BoardFailure.ideaNotAvailable
        ..idea = catIdea;
      await tester.tap(find.text('Draw it alone'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('This idea is from an earlier day.'),
        findsOneWidget,
      );
      expect(find.text('A cat reading'), findsOneWidget);
      expect(find.byType(BoardRoomScreen), findsNothing);
    });

    testWidgets('with others opens the form, for a free board', (tester) async {
      await open(tester);
      await tester.tap(find.text('Draw it with others'));
      await tester.pumpAndSettle();
      expect(find.text(ghostIdea.text.en), findsOneWidget);
      expect(find.text('Board type'), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        'A ghost in a wool hat holding a warm…',
      );
      await tester.ensureVisible(find.text('Public'));
      await tester.tap(find.text('Public'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Create board'));
      await tester.pumpAndSettle();
      expect(boards.createCalls.single.visibility, BoardVisibility.public);
      expect(boards.createCalls.single.maxPlayers, 4);
      expect(ideas.ofBoards.values, [ghostIdea]);
      expect(find.byType(BoardRoomScreen), findsOneWidget);
    });

    testWidgets('the form is the usual one when there is no idea', (
      tester,
    ) async {
      ideas.idea = null;
      final container = await open(tester);
      await goTo(tester, container, AppRoutes.createWith(idea: true));
      expect(find.text('Board type'), findsOneWidget);
    });
  });

  group('in the room', () {
    testWidgets('every member sees it, also once the board is finished', (
      tester,
    ) async {
      final boards = FakeBoardsRepository();
      final ideas = FakeDailyIdeaRepository();
      final live = boards.addBoard();
      final finished = boards.addBoard(status: BoardStatus.finished);
      ideas.ofBoards
        ..[live.id] = ghostIdea
        ..[finished.id] = catIdea;
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        ideas: ideas,
      );
      await goTo(tester, container, AppRoutes.boardPath(live.id));
      expect(find.text(ghostIdea.text.ar), findsOneWidget);
      expect(
        find.bySemanticsLabel('الفكرة: ${ghostIdea.text.ar}'),
        findsOneWidget,
      );
      await goTo(tester, container, AppRoutes.boardPath(finished.id));
      expect(find.text('قطة تقرأ'), findsOneWidget);
    });

    testWidgets('nothing without an idea or when it does not load', (
      tester,
    ) async {
      final boards = FakeBoardsRepository();
      final ideas = FakeDailyIdeaRepository();
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        boards: boards,
        ideas: ideas,
      );
      await goTo(tester, container, AppRoutes.boardPath(boards.addBoard().id));
      expect(find.byIcon(Icons.lightbulb_outline_rounded), findsNothing);
      ideas.readFailure = BoardFailure.network;
      await goTo(tester, container, AppRoutes.boardPath(boards.addBoard().id));
      expect(find.byType(BoardRoomScreen), findsOneWidget);
      expect(find.byIcon(Icons.lightbulb_outline_rounded), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
