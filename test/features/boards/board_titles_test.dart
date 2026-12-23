import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/application/board_title_order.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/presentation/create_board_screen.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_ideas.dart';
import '../../helpers/pump_app.dart';

void main() {
  String shownTitle(WidgetTester tester) =>
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text;

  Future<void> tapShuffle(WidgetTester tester) async {
    final button = find.byIcon(Icons.casino_outlined);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  Set<String> allTitles(Locale locale) {
    final l10n = lookupAppLocalizations(locale);
    return {
      for (var i = 0; i < kBoardTitleIdeaCount; i++) l10n.boardTitleIdea('$i'),
    };
  }

  group('the order', () {
    test('has every title once before any comes again, and never the same '
        'twice in a row', () {
      for (var seed = 0; seed < 200; seed++) {
        final random = Random(seed);
        final order = BoardTitleOrder();
        int? last;
        for (var round = 0; round < 5; round++) {
          final shown = [
            for (var i = 0; i < kBoardTitleIdeaCount; i++) order.next(random),
          ];
          expect(shown.toSet(), hasLength(kBoardTitleIdeaCount));
          expect(shown.first, isNot(last), reason: 'seed $seed');
          last = shown.last;
        }
      }
    });

    test('is shuffled again, by the given random', () {
      List<int> rounds(int seed) {
        final random = Random(seed);
        final order = BoardTitleOrder();
        return [
          for (var i = 0; i < 2 * kBoardTitleIdeaCount; i++) order.next(random),
        ];
      }

      final shown = rounds(1);
      expect(rounds(1), shown);
      expect(rounds(2), isNot(shown));
      expect(
        shown.sublist(kBoardTitleIdeaCount),
        isNot(shown.sublist(0, kBoardTitleIdeaCount)),
      );
    });
  });

  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;

    test('every title in the texts is suggested ($language)', () {
      final arb = jsonDecode(
        File('lib/l10n/app_$language.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final cases = RegExp(r'(\w+)\{')
          .allMatches(arb['boardTitleIdea'] as String)
          .map((m) => m[1]);
      expect(cases, [
        for (var i = 0; i < kBoardTitleIdeaCount - 1; i++) '$i',
        'other',
      ]);
    });

    testWidgets('the first 40 titles are all different ($language)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: CreateBoardScreen(random: Random(7)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The first one is there before any tap. The 40th tap starts again.
      final shown = [shownTitle(tester)];
      for (var i = 0; i < 40; i++) {
        await tapShuffle(tester);
        shown.add(shownTitle(tester));
      }
      expect(shown.take(40).toSet(), hasLength(40));
      expect(shown.take(40).toSet(), allTitles(locale));
      expect(shown[40], isNot(shown[39]));
      for (final title in shown) {
        expect(title, normalizeBoardTitle(title));
        expect(title.runes.length, inInclusiveRange(1, kBoardTitleMaxLength));
      }
    });
  }

  testWidgets('opening the form again goes on with the order', (tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      locale: const Locale('en'),
    );
    final shown = <String>[];
    for (var visit = 0; visit < 8; visit++) {
      await goTo(tester, container, AppRoutes.create);
      shown.add(shownTitle(tester));
      for (var i = 0; i < 4; i++) {
        await tapShuffle(tester);
        shown.add(shownTitle(tester));
      }
      await goTo(tester, container, AppRoutes.home);
      expect(find.byType(CreateBoardScreen), findsNothing);
    }
    expect(shown, hasLength(40));
    expect(shown.toSet(), allTitles(const Locale('en')));
  });

  // The title of the idea is there first and is not one of the 40.
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('after the title of an idea, 40 taps show 40 different ones '
        '(${locale.languageCode})', (tester) async {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository.signedIn(),
        ideas: FakeDailyIdeaRepository(catIdea),
        locale: locale,
      );
      await goTo(tester, container, AppRoutes.createWith(idea: true));
      expect(shownTitle(tester), catIdea.boardTitle(locale.languageCode));
      final shown = <String>[];
      for (var i = 0; i < 40; i++) {
        await tapShuffle(tester);
        shown.add(shownTitle(tester));
      }
      expect(shown.toSet(), hasLength(40));
      expect(shown.toSet(), allTitles(locale));
    });
  }
}
