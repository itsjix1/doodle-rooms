import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_providers.dart';

/// Runs [action] if the user has an account; for guests, opens the
/// "sign up to continue" sheet instead.
///
/// Wrap every action that needs an account (creating or joining a room,
/// voice, saving, publishing) with this. After the guest signs in or signs
/// up, the router opens [returnTo]: pass the action's destination when it
/// is a route, otherwise it defaults to the current location.
///
/// Returns true when [action] ran.
Future<bool> requireAccount(
  BuildContext context,
  VoidCallback action, {
  String? returnTo,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(isSignedInProvider)) {
    action();
    return true;
  }
  final router = GoRouter.of(context);
  final from = returnTo ?? router.state.uri.toString();
  await showAccountGateSheet(context, returnTo: from);
  return false;
}

/// Opens [AccountGateSheet]. Its buttons start the auth flow with
/// [returnTo] as the return path.
Future<void> showAccountGateSheet(
  BuildContext context, {
  required String returnTo,
}) {
  final router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (sheetContext) => AccountGateSheet(
      onCreateAccount: () {
        Navigator.of(sheetContext).pop();
        router.go(AppRoutes.withReturn(AppRoutes.signUp, returnTo));
      },
      onSignIn: () {
        Navigator.of(sheetContext).pop();
        router.go(AppRoutes.withReturn(AppRoutes.signIn, returnTo));
      },
      onNotNow: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Branded sheet telling a guest that an action needs an account.
class AccountGateSheet extends StatelessWidget {
  const AccountGateSheet({
    super.key,
    required this.onCreateAccount,
    required this.onSignIn,
    required this.onNotNow,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onSignIn;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: AppColors.pink,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.brush_rounded,
                    size: 38,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                l10n.accountGateTitle,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.accountGateMessage,
              style: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: onCreateAccount,
              child: Text(l10n.welcomeCreateAccount),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: onSignIn,
              child: Text(l10n.welcomeSignIn),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.ink),
              onPressed: onNotNow,
              child: Text(l10n.accountGateNotNow),
            ),
          ],
        ),
      ),
    );
  }
}
