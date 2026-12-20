import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/domain/board_failure.dart';
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import '../community_messages.dart';
import 'post_credit_controls.dart' show CommunityErrorText;
import 'rules_link.dart';

/// Reports a post for one of a few reasons; there is nothing to write. Pops
/// with true once it was sent.
class ReportSheet extends ConsumerStatefulWidget {
  const ReportSheet({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<ReportSheet> {
  ReportReason? _reason;
  bool _busy = false;
  BoardFailureException? _error;

  Future<void> _send(ReportReason reason) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(communityActionsProvider)
        .report(widget.postId, reason);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final reason = _reason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.communityReportTitle, style: textTheme.titleLarge),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.communityReportNote,
          style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
        ),
        const SizedBox(height: 8),
        RadioGroup<ReportReason>(
          groupValue: reason,
          onChanged: (value) {
            if (!_busy) setState(() => _reason = value);
          },
          child: Column(
            children: [
              for (final option in ReportReason.values)
                RadioListTile<ReportReason>(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppColors.teal,
                  value: option,
                  title: Text(l10n.reportReasonName(option)),
                ),
            ],
          ),
        ),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: RulesLink(),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          CommunityErrorText(error: error),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy || reason == null ? null : () => _send(reason),
          child: Text(l10n.communityReportSend),
        ),
      ],
    );
  }
}
