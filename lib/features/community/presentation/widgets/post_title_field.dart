import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../boards/domain/board.dart' show kBoardTitleMaxLength;

/// The field for the title of a post, with a [note] on who sees it.
class PostTitleField extends StatelessWidget {
  const PostTitleField({
    super.key,
    required this.controller,
    required this.note,
    this.enabled = true,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String note;
  final bool enabled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        enabled: enabled,
        autofocus: autofocus,
        maxLength: kBoardTitleMaxLength,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l10n.communityTitleLabel,
          helperText: note,
          helperMaxLines: 3,
          helperStyle: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppColors.mutedText),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.communityTitleClear,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: enabled ? controller.clear : null,
                ),
        ),
      ),
    );
  }
}
