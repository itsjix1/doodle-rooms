import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth_repository.dart';

/// Pumps the whole app on a phone-sized screen with [repository].
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required FakeAuthRepository repository,
  Locale? locale,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(repository)],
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
