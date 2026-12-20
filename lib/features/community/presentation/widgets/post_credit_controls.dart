import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../boards/domain/board_failure.dart';
import '../../../boards/presentation/widgets/confirm_dialog.dart';
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';

/// What someone who has a part in a post can do with it: show their own name,
/// or withdraw it for everyone. Withdrawing is permanent, so it asks first.
class PostCreditControls extends ConsumerStatefulWidget {
  const PostCreditControls({
    super.key,
    required this.postId,
    required this.status,
    required this.nameShown,
    this.onWithdrawn,
  });

  final String postId;
  final PostStatus status;
  final bool nameShown;

  final VoidCallback? onWithdrawn;

  @override
  ConsumerState<PostCreditControls> createState() => _PostCreditControlsState();
}

class _PostCreditControlsState extends ConsumerState<PostCreditControls> {
  bool _busy = false;
  BoardFailureException? _error;

  Future<bool> _run(
    Future<BoardFailureException?> Function(CommunityActions actions) action,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await action(ref.read(communityActionsProvider));
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
    return error == null;
  }

  Future<void> _withdraw() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final done = l10n.communityWithdrawn;
    final confirmed = await showConfirmDialog(
      context,
      message: l10n.communityWithdrawConfirm,
      confirmLabel: l10n.communityWithdraw,
      destructive: true,
      cancelByDefault: true,
    );
    if (!confirmed || !mounted) return;
    if (!await _run((actions) => actions.withdraw(widget.postId))) return;
    showCommunityMessage(messenger, done);
    if (mounted) widget.onWithdrawn?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    if (!widget.status.canWithdraw) {
      return Text(l10n.postStatusName(widget.status), style: small);
    }
    final name = ref.watch(currentProfileProvider).value?.displayName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ShowNameSwitch(
          value: widget.nameShown,
          name: name,
          onChanged: _busy
              ? null
              : (shown) => _run(
                  (actions) =>
                      actions.setNameShown(widget.postId, shown: shown),
                ),
        ),
        Row(
          children: [
            Expanded(child: Text(l10n.communityWithdrawNote, style: small)),
            const SizedBox(width: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error, width: 1.5),
              ),
              onPressed: _busy ? null : _withdraw,
              child: Text(l10n.communityWithdraw),
            ),
          ],
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: CommunityErrorText(error: error),
          ),
      ],
    );
  }
}

/// "Show my name", with how the user appears either way.
class ShowNameSwitch extends StatelessWidget {
  const ShowNameSwitch({
    super.key,
    required this.value,
    required this.name,
    required this.onChanged,
  });

  final bool value;

  /// The user's display name; null while it is not known.
  final String? name;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shown = value ? name : l10n.communityAnotherArtist;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeTrackColor: AppColors.teal,
      title: Text(l10n.communityShowMyName),
      subtitle: shown == null ? null : Text(l10n.communityShownAs(shown)),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Why something did not work, where the user is looking.
class CommunityErrorText extends StatelessWidget {
  const CommunityErrorText({super.key, required this.error});

  final BoardFailureException error;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      AppLocalizations.of(context).communityFailureMessage(error),
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: AppColors.error),
    ),
  );
}
