import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../localization/locale_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';
import '../widgets/placeholder_view.dart';

/// Shown instead of the app when the backend configuration is missing or
/// invalid, so a bad build fails visibly instead of crashing.
///
/// In debug builds it also lists the problems and how to fix them.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.problems});

  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: AppLocales.fallback,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            body: SafeArea(
              child: PlaceholderView(
                icon: Icons.cloud_off_rounded,
                title: l10n.configErrorTitle,
                message: l10n.configErrorMessage,
                accentColor: AppColors.mustard,
                footer: kDebugMode ? _DebugDetails(problems: problems) : null,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DebugDetails extends StatelessWidget {
  const _DebugDetails({required this.problems});

  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace');

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.smAll,
        ),
        child: SelectableText(
          [
            'Debug details:',
            ...problems.map((p) => '- $p'),
            '',
            'Copy env.example.json to env.json and fill in the values: the '
                'URL and publishable key of your Supabase project, and the '
                'client ID of the Google Cloud "Web application" OAuth '
                'client. Then run:',
            'flutter run --dart-define-from-file=env.json',
          ].join('\n'),
          style: style,
        ),
      ),
    );
  }
}
