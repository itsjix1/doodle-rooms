import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/locale_provider.dart';
import '../../../../l10n/app_localizations.dart';

/// Lets the user pick Arabic or English.
class LanguageSwitch extends ConsumerWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(localeProvider);

    return Column(
      children: [
        Text(
          l10n.languageTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: AppLocales.arabic.languageCode,
              label: Text(l10n.languageArabic),
            ),
            ButtonSegment(
              value: AppLocales.english.languageCode,
              label: Text(l10n.languageEnglish),
            ),
          ],
          selected: {locale.languageCode},
          onSelectionChanged: (selection) => ref
              .read(localeProvider.notifier)
              .setLocale(Locale(selection.first)),
        ),
      ],
    );
  }
}
