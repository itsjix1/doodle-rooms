import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/placeholder_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/domain/board_failure.dart';
import '../../../boards/presentation/board_messages.dart';
import '../../application/progress_providers.dart';
import '../../domain/progress.dart';

/// [builder] with the user's progress once it is known; until then a spinner,
/// or an error with a retry button.
class ProgressLoadView extends ConsumerWidget {
  const ProgressLoadView({super.key, required this.builder});

  final Widget Function(BuildContext context, Progress progress) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(progressProvider);
    if (state.value case final progress?) return builder(context, progress);
    if (state.error case final error? when !state.isLoading) {
      return PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.progressError,
        message: l10n.boardFailureMessage(boardFailureOf(error)),
        footer: FilledButton(
          onPressed: () => ref.invalidate(progressProvider),
          child: Text(l10n.retry),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

/// Says why a change of the profile failed.
void showProgressFailure(BuildContext context, BoardFailure failure) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).boardFailureMessage(failure),
          ),
        ),
      );
