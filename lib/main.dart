import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/config_error_app.dart';
import 'core/config/env.dart';
import 'core/localization/locale_provider.dart';
import 'core/localization/locale_store.dart';
import 'features/canvas/rendering/brush_stamps.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final problems = Env.problems;
  if (problems.isNotEmpty) {
    runApp(ConfigErrorApp(problems: problems));
    return;
  }

  // Meanwhile, so that no stroke has to wait for them.
  final stamps = BrushStamps.load();
  try {
    await Supabase.initialize(
      url: Env.supabaseUrl.trim(),
      publishableKey: Env.supabasePublishableKey.trim(),
    );
  } catch (error) {
    debugPrint('Supabase initialization failed: $error');
    runApp(
      ConfigErrorApp(
        problems: [
          'Supabase.initialize failed${kDebugMode ? ': $error' : '.'}',
        ],
      ),
    );
    return;
  }

  // Before the first frame, so that the app does not switch in front of the
  // user.
  final language = await const SharedPrefsLocaleStore().read();
  await stamps;
  runApp(
    ProviderScope(
      overrides: [
        savedLocaleProvider.overrideWithValue(AppLocales.of(language)),
      ],
      child: const DoodleRoomsApp(),
    ),
  );
}
