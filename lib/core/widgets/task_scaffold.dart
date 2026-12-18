import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../router/app_routes.dart';
import '../theme/app_colors.dart';

/// Leaves a full-screen task: back to the screen it was opened from, or
/// home when it was opened directly (a link, or after signing in).
void closeTask(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(AppRoutes.home);

/// Full-screen route above the shell (no bottom navigation) for a single
/// task such as creating or joining a board.
///
/// Shows a back button, or a close button with [closeIcon], which runs
/// [onClose] (by default [closeTask]). [bottomAction], usually the
/// primary button, is pinned under the [body] in a [BottomActionBar], so
/// it stays above the system navigation and above the keyboard.
class TaskScaffold extends StatelessWidget {
  const TaskScaffold({
    super.key,
    required this.body,
    this.title,
    this.bottomAction,
    this.actions,
    this.closeIcon = false,
    this.onClose,
  });

  final Widget body;
  final String? title;
  final Widget? bottomAction;
  final List<Widget>? actions;

  /// A close (×) button instead of a back arrow.
  final bool closeIcon;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void close() => (onClose ?? () => closeTask(context))();
    final bottomAction = this.bottomAction;

    return Scaffold(
      appBar: AppBar(
        leading: closeIcon
            ? IconButton(
                tooltip: l10n.closeScreen,
                icon: const Icon(Icons.close_rounded),
                onPressed: close,
              )
            : BackButton(onPressed: close),
        title: title == null ? null : Text(title!),
        actions: actions,
      ),
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              top: false,
              bottom: bottomAction == null,
              child: body,
            ),
          ),
          if (bottomAction != null) BottomActionBar(child: bottomAction),
        ],
      ),
    );
  }
}

/// Bottom area of a task screen holding its primary action, on the screen
/// background with a hairline above it, padded above the system
/// navigation (gesture bar or buttons).
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      // The system inset, then a gap above it. With the keyboard open the
      // inset is zero and the gap keeps the button off the keyboard.
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: child,
        ),
      ),
    );
  }
}
