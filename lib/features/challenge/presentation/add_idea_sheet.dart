import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../scrapbook/domain/board_item.dart' show noteLength;
import '../domain/challenge.dart';
import 'challenge_widgets.dart';

/// An idea to add: a random card of [mood] (any when null), or the member's
/// own [text].
typedef IdeaRequest = ({PromptMood? mood, String? text});

/// Asks which idea to add; null when dismissed. Own ideas only with
/// [ownIdeas].
Future<IdeaRequest?> showAddIdeaSheet(
  BuildContext context, {
  required bool ownIdeas,
}) => showChallengeSheet<IdeaRequest>(
  context,
  builder: (_) => AddIdeaSheet(ownIdeas: ownIdeas),
);

/// Keeps an own idea within [kIdeaMaxLength] characters as the server counts
/// them, without cutting an emoji in half.
class IdeaLengthFormatter extends TextInputFormatter {
  const IdeaLengthFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (noteLength(newValue.text) <= kIdeaMaxLength) return newValue;
    // Typing at the limit changes nothing; a long paste is cut.
    if (noteLength(oldValue.text) == kIdeaMaxLength) return oldValue;
    final kept = StringBuffer();
    var length = 0;
    for (final character in newValue.text.characters) {
      length += noteLength(character);
      if (length > kIdeaMaxLength) break;
      kept.write(character);
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class AddIdeaSheet extends StatefulWidget {
  const AddIdeaSheet({super.key, required this.ownIdeas});

  final bool ownIdeas;

  @override
  State<AddIdeaSheet> createState() => _AddIdeaSheetState();
}

class _AddIdeaSheetState extends State<AddIdeaSheet> {
  late final TextEditingController _text = TextEditingController()
    ..addListener(() => setState(() {}));
  PromptMood? _mood;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submitOwn() {
    final text = normalizeIdea(_text.text);
    if (text.isEmpty) return;
    Navigator.of(context).pop<IdeaRequest>((mood: null, text: text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    Widget choice(PromptMood? mood) => ChoiceChip(
      label: Text(
        mood == null
            ? l10n.challengeAnyMood
            : '${l10n.moodName(mood)} ${mood.emoji}',
      ),
      selected: mood == _mood,
      showCheckmark: false,
      selectedColor: AppColors.pink,
      backgroundColor: AppColors.surface,
      labelStyle: textTheme.labelLarge?.copyWith(color: AppColors.ink),
      side: BorderSide(
        color: mood == _mood ? AppColors.ink : AppColors.outline,
        width: 1.5,
      ),
      shape: const StadiumBorder(),
      onSelected: (_) => setState(() => _mood = mood),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.challengeAddIdeaTitle, style: textTheme.titleLarge),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 2,
          children: [choice(null), ...PromptMood.values.map(choice)],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () =>
              Navigator.of(context).pop<IdeaRequest>((mood: _mood, text: null)),
          icon: const Icon(Icons.style_rounded),
          label: Text(l10n.challengeDrawCard),
        ),
        if (widget.ownIdeas) ...[
          const SizedBox(height: 22),
          Text(l10n.challengeWriteIdea, style: textTheme.titleMedium),
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            textDirection: _text.text.trim().isEmpty
                ? Directionality.of(context)
                : ideaDirection(_text.text),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            inputFormatters: const [IdeaLengthFormatter()],
            onSubmitted: (_) => _submitOwn(),
            decoration: InputDecoration(
              hintText: l10n.challengeIdeaHint,
              counterText: '${noteLength(_text.text)}/$kIdeaMaxLength',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: normalizeIdea(_text.text).isEmpty ? null : _submitOwn,
            child: Text(l10n.challengeAddIdea),
          ),
        ],
      ],
    );
  }
}
