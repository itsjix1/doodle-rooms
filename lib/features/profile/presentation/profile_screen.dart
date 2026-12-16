import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/locale_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';

/// Placeholder profile screen. Hosts the language switch for now.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: FloatingNavBar.reservedHeight),
        child: PlaceholderView(
          icon: Icons.person_rounded,
          title: l10n.profileScreenTitle,
          message: l10n.comingSoon,
          accentColor: AppColors.lavender,
          footer: const LanguageSwitch(),
        ),
      ),
    );
  }
}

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
