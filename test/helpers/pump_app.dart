import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/boards/application/boards_providers.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_providers.dart';
import 'package:doodle_rooms/features/live/application/live_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth_repository.dart';
import 'fake_boards_repository.dart';
import 'fake_realtime.dart';
import 'fake_strokes_repository.dart';

/// Texts sent to the share sheet by [pumpApp]'s fake.
typedef SharedTexts = List<String>;

/// Pumps the whole app on a phone-sized screen with [repository] and
/// [boards] (an empty [FakeBoardsRepository] by default), [strokes] and
/// [drafts] (empty fakes by default), and [realtime] for the live channels
/// (a fake hub by default; nothing touches the network). Shared texts go to
/// [shared] instead of the system share sheet.
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required FakeAuthRepository repository,
  FakeBoardsRepository? boards,
  FakeStrokesRepository? strokes,
  MemoryDraftStore? drafts,
  FakeRealtimeHub? realtime,
  SharedTexts? shared,
  Locale? locale,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      boardsRepositoryProvider.overrideWithValue(
        boards ?? FakeBoardsRepository(),
      ),
      strokesRepositoryProvider.overrideWithValue(
        strokes ?? FakeStrokesRepository(),
      ),
      draftStoreProvider.overrideWithValue(drafts ?? MemoryDraftStore()),
      boardChannelFactoryProvider.overrideWithValue(
        (realtime ?? FakeRealtimeHub()).open,
      ),
      shareTextProvider.overrideWithValue((text) async => shared?.add(text)),
    ],
  );
  addTearDown(container.dispose);
  if (locale != null) {
    container.read(localeProvider.notifier).setLocale(locale);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const DoodleRoomsApp(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Navigates with the app router and waits for the result.
Future<void> goTo(
  WidgetTester tester,
  ProviderContainer container,
  String location,
) async {
  container.read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

/// The current router location.
String currentLocation(ProviderContainer container) =>
    container.read(routerProvider).state.uri.toString();
