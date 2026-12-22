import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/progress/application/progress_providers.dart';
import 'package:doodle_rooms/features/progress/presentation/progress_toasts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProgressRepository progress;

  setUp(() => progress = FakeProgressRepository());

  Future<ProviderContainer> start(
    WidgetTester tester, {
    FakeAuthRepository? auth,
    Locale locale = const Locale('en'),
  }) => pumpApp(
    tester,
    repository: auth ?? FakeAuthRepository.signedIn(),
    progress: progress,
    locale: locale,
  );

  Future<void> refresh(WidgetTester tester, ProviderContainer container) async {
    container.invalidate(progressProvider);
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(ProgressToasts.duration);
    await tester.pumpAndSettle();
  }

  testWidgets('nothing new, no toast', (tester) async {
    await start(tester);
    expect(find.textContaining('You reached'), findsNothing);
    expect(find.textContaining('unlocked:'), findsNothing);
    expect(progress.changes, isEmpty);
  });

  testWidgets('a level, then an achievement, each once', (tester) async {
    progress
      ..reachLevel(4)
      ..unlockAchievement('boards_10');
    final container = await start(tester);
    expect(find.text('You reached level 4!'), findsOneWidget);
    expect(progress.changes, ['seen 4 []']);
    await wait(tester);
    expect(find.text('You reached level 4!'), findsNothing);
    expect(
      find.text('Achievement unlocked: Ten boards together'),
      findsOneWidget,
    );
    expect(progress.changes, ['seen 4 []', 'seen null [boards_10]']);
    await wait(tester);
    expect(find.textContaining('unlocked:'), findsNothing);

    await refresh(tester, container);
    expect(find.textContaining('You reached'), findsNothing);
    expect(progress.changes, hasLength(2));
  });

  testWidgets('another device of the user does not repeat it', (tester) async {
    progress.reachLevel(4);
    await start(tester);
    expect(find.text('You reached level 4!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await start(tester);
    expect(find.text('You reached level 4!'), findsNothing);
  });

  testWidgets('it is not repeated when marking it failed', (tester) async {
    final container = await start(tester);
    progress.reachLevel(4);
    await refresh(tester, container);
    // The server forgets that it was shown, as if the call had been lost.
    progress.json['new_level'] = 4;
    await wait(tester);
    await refresh(tester, container);
    expect(find.text('You reached level 4!'), findsNothing);
  });

  testWidgets('several achievements share one toast', (tester) async {
    progress
      ..unlockAchievement('boards_10')
      ..unlockAchievement('posts_1')
      ..unlockAchievement('level_5');
    await start(tester, locale: const Locale('ar'));
    expect(find.text('3 إنجازات جديدة'), findsOneWidget);
    expect(progress.changes, ['seen null [boards_10, posts_1, level_5]']);
  });

  testWidgets('a tap opens the achievements', (tester) async {
    progress.unlockAchievement('posts_1');
    await start(tester);
    await tester.tap(find.text('Achievement unlocked: Out in the open'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 16 unlocked'), findsNothing);
    expect(find.text('4 of 16 unlocked'), findsOneWidget);
    expect(find.textContaining('Achievement unlocked:'), findsNothing);
  });

  testWidgets('it goes away with the user', (tester) async {
    progress.reachLevel(4);
    final auth = FakeAuthRepository.signedIn();
    await start(tester, auth: auth);
    expect(find.text('You reached level 4!'), findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('You reached level 4!'), findsNothing);
  });

  testWidgets('no toast when the progress cannot be read', (tester) async {
    progress
      ..reachLevel(4)
      ..failure = BoardFailure.network;
    await start(tester);
    expect(find.textContaining('You reached'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
