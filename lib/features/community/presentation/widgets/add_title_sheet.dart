import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../boards/domain/board_failure.dart';
import '../../../challenge/presentation/challenge_widgets.dart'
    show challengePrimaryStyle, showChallengeSheet;
import '../../application/community_providers.dart';
import '../../domain/post.dart';
import 'post_credit_controls.dart' show CommunityErrorText;
import 'post_title_field.dart';

/// Gives an own post without a title its title, once. Closes when it is saved.
class AddTitleSheet extends ConsumerStatefulWidget {
  const AddTitleSheet({super.key, required this.postId});

  final String postId;

  static Future<void> show(BuildContext context, String postId) =>
      showChallengeSheet<void>(
        context,
        builder: (_) => AddTitleSheet(postId: postId),
      );

  @override
  ConsumerState<AddTitleSheet> createState() => _AddTitleSheetState();
}

class _AddTitleSheetState extends ConsumerState<AddTitleSheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  BoardFailureException? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(String title) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(communityActionsProvider)
        .addTitle(widget.postId, title);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.communityTitleAdd,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 16),
        PostTitleField(
          controller: _controller,
          note: l10n.communityTitleAddNote,
          enabled: !_busy,
          autofocus: true,
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          CommunityErrorText(error: error),
        ],
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: _controller,
          builder: (context, value, _) {
            final title = normalizePostTitle(value.text);
            return FilledButton(
              style: challengePrimaryStyle(),
              onPressed: _busy || title == null ? null : () => _save(title),
              child: Text(l10n.communityTitleSave),
            );
          },
        ),
      ],
    );
  }
}
