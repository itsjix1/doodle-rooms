import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../canvas/presentation/canvas_palette.dart';
import '../domain/board_item.dart';
import '../rendering/item_painting.dart';

/// Text colours that can be read on the canvas and on a paper note.
final List<PaletteColor> kNoteColors = [
  PaletteColor(AppColors.ink, (l10n) => l10n.colorBlack),
  PaletteColor(AppColors.teal, (l10n) => l10n.colorTeal),
  PaletteColor(AppColors.error, (l10n) => l10n.colorRed),
  PaletteColor(AppColors.pink, (l10n) => l10n.colorPink),
  PaletteColor(AppColors.lavenderDark, (l10n) => l10n.colorPurple),
];

/// Writes a new note, or changes [initial]. Null when dismissed.
Future<NoteContent?> showNoteEditorSheet(
  BuildContext context, {
  NoteContent? initial,
}) => showModalBottomSheet<NoteContent>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
  ),
  builder: (_) => NoteEditorSheet(initial: initial),
);

/// Keeps a note within [kNoteMaxLength] characters as the server counts them,
/// without cutting an emoji in half.
class NoteLengthFormatter extends TextInputFormatter {
  const NoteLengthFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (noteLength(newValue.text) <= kNoteMaxLength) return newValue;
    // Typing at the limit changes nothing; a long paste is cut.
    if (noteLength(oldValue.text) == kNoteMaxLength) return oldValue;
    final kept = StringBuffer();
    var length = 0;
    for (final character in newValue.text.characters) {
      length += noteLength(character);
      if (length > kNoteMaxLength) break;
      kept.write(character);
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class NoteEditorSheet extends StatefulWidget {
  const NoteEditorSheet({super.key, this.initial});

  final NoteContent? initial;

  @override
  State<NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<NoteEditorSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial?.text,
  )..addListener(() => setState(() {}));
  late Color _color = widget.initial?.color ?? AppColors.ink;
  late NoteSize _size = widget.initial?.size ?? NoteSize.medium;
  late bool _paper = widget.initial?.paper ?? true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final text = normalizeNoteText(_text.text);
    if (text.isEmpty) return;
    Navigator.of(
      context,
    ).pop(NoteContent(text: text, color: _color, size: _size, paper: _paper));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final empty = normalizeNoteText(_text.text).isEmpty;
    final direction = _text.text.trim().isEmpty
        ? Directionality.of(context)
        : noteDirection(_text.text);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null ? l10n.noteTitleNew : l10n.noteTitleEdit,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              textDirection: direction,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: const [NoteLengthFormatter()],
              style: textTheme.bodyLarge?.copyWith(
                color: _color,
                fontWeight: FontWeight.w500,
                fontSize: switch (_size) {
                  NoteSize.small => 16,
                  NoteSize.medium => 20,
                  NoteSize.large => 26,
                },
              ),
              decoration: InputDecoration(
                hintText: l10n.noteHint,
                filled: true,
                fillColor: _paper ? const Color(0xFFFFF3B8) : AppColors.white,
                counterText: '${noteLength(_text.text)}/$kNoteMaxLength',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final entry in kNoteColors)
                  _ColorDot(
                    color: entry.color,
                    label: entry.name(l10n),
                    selected: entry.color == _color,
                    onTap: () => setState(() => _color = entry.color),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<NoteSize>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: NoteSize.small,
                  label: Text(l10n.noteSizeSmall),
                ),
                ButtonSegment(
                  value: NoteSize.medium,
                  label: Text(l10n.noteSizeMedium),
                ),
                ButtonSegment(
                  value: NoteSize.large,
                  label: Text(l10n.noteSizeLarge),
                ),
              ],
              selected: {_size},
              onSelectionChanged: (selection) =>
                  setState(() => _size = selection.first),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.notePaper),
              value: _paper,
              onChanged: (value) => setState(() => _paper = value),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: empty ? null : _submit,
              child: Text(
                widget.initial == null ? l10n.noteAdd : l10n.noteSave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: kMinTouchTarget / 2,
      child: SizedBox.square(
        dimension: kMinTouchTarget,
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AppColors.ink : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
        ),
      ),
    ),
  );
}
