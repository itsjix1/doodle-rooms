import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/config_error_app.dart';
import 'core/config/env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final problems = Env.problems;
  if (problems.isNotEmpty) {
    runApp(ConfigErrorApp(problems: problems));
    return;
  }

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

  runApp(const ProviderScope(child: DoodleRoomsApp()));
}
