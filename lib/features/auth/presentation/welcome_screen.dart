import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/locale_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import 'widgets/google_sign_in_button.dart';

/// Entry to the auth flow: create an account, sign in, or go back to
/// browsing as a guest.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _LanguageToggle(),
                      ),
                      const Spacer(),
                      const Center(child: _DoodleBadge()),
                      const SizedBox(height: 32),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.appTitle,
                          style: textTheme.displaySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.welcomeTagline,
                        style: textTheme.titleMedium?.copyWith(
                          color: AppColors.mutedText,
                          fontWeight: FontWeight.w400,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const Spacer(),
                      const SizedBox(height: 32),
                      const ContinueWithGoogleButton(),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                        ),
                        onPressed: () => context.go(AppRoutes.signUp),
                        child: Text(l10n.welcomeCreateAccount),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                        ),
                        onPressed: () => context.go(AppRoutes.signIn),
                        child: Text(l10n.welcomeSignIn),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.ink,
                        ),
                        onPressed: () => context.go(AppRoutes.home),
                        child: Text(l10n.welcomeContinueAsGuest),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches between Arabic and English before signing in.
class _LanguageToggle extends ConsumerWidget {
  const _LanguageToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isArabic =
        ref.watch(localeProvider).languageCode ==
        AppLocales.arabic.languageCode;

    return Semantics(
      label: l10n.languageTitle,
      child: TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: AppColors.ink),
        icon: const Icon(Icons.language_rounded),
        label: Text(isArabic ? l10n.languageEnglish : l10n.languageArabic),
        onPressed: () => ref
            .read(localeProvider.notifier)
            .setLocale(isArabic ? AppLocales.english : AppLocales.arabic),
      ),
    );
  }
}

/// Decorative cluster of colored doodle icons.
class _DoodleBadge extends StatelessWidget {
  const _DoodleBadge();

  @override
  Widget build(BuildContext context) {
    Widget bubble(Color color, IconData icon, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, size: size * 0.46, color: AppColors.ink),
    );

    return ExcludeSemantics(
      child: SizedBox(
        width: 220,
        height: 190,
        child: Stack(
          children: [
            PositionedDirectional(
              top: 20,
              start: 40,
              child: bubble(AppColors.pink, Icons.brush_rounded, 132),
            ),
            PositionedDirectional(
              top: 0,
              end: 6,
              child: bubble(AppColors.mustard, Icons.palette_rounded, 72),
            ),
            PositionedDirectional(
              bottom: 0,
              start: 0,
              child: bubble(AppColors.lavender, Icons.gesture_rounded, 80),
            ),
            PositionedDirectional(
              bottom: 8,
              end: 0,
              child: bubble(AppColors.orange, Icons.groups_rounded, 58),
            ),
          ],
        ),
      ),
    );
  }
}
