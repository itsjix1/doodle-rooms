import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';

/// What the forms of the account screens have in common: a request at a time,
/// its error, and leaving with a short message.
mixin AccountForm<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  bool submitted = false;
  AuthFailure? failure;

  AutovalidateMode get autovalidateMode => submitted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  /// Runs [action] when the form is valid. Returns whether it worked.
  Future<bool> submit(Future<void> Function() action) async {
    if (busy) return false;
    FocusScope.of(context).unfocus();
    setState(() {
      submitted = true;
      failure = null;
    });
    if (!(formKey.currentState?.validate() ?? true)) return false;
    return run(action);
  }

  /// Runs [action] without looking at the form.
  Future<bool> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) setState(() => failure = failureOf(error));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void showMessage(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void leave(String message) {
    if (!mounted) return;
    showMessage(message);
    context.canPop() ? context.pop() : context.go(AppRoutes.account);
  }

  String failureText(AppLocalizations l10n, AuthFailure failure) =>
      l10n.authFailureMessage(failure);

  /// The error above the main button; null without one.
  Widget? errorBanner(AppLocalizations l10n) => switch (failure) {
    null => null,
    final failure => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: FormErrorBanner(message: failureText(l10n, failure)),
    ),
  };
}
