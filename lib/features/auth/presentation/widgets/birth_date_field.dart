import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/auth_validators.dart';

/// Read-only field that opens a date picker for the date of birth.
///
/// [validator] runs on submit and right after a date is picked, so an age
/// problem shows without waiting for the form to be submitted.
class BirthDateField extends StatefulWidget {
  const BirthDateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.validator,
    this.enabled = true,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String? Function(DateTime? value) validator;
  final bool enabled;

  @override
  State<BirthDateField> createState() => _BirthDateFieldState();
}

class _BirthDateFieldState extends State<BirthDateField> {
  final _fieldKey = GlobalKey<FormFieldState<String>>();
  final _controller = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The date format follows the locale.
    _scheduleSync();
  }

  @override
  void didUpdateWidget(BirthDateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _scheduleSync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _format(DateTime? value) => value == null
      ? ''
      : MaterialLocalizations.of(context).formatMediumDate(value);

  /// Shows [BirthDateField.value] in the current locale's format. Runs
  /// after the frame: changing the text notifies the enclosing [Form],
  /// which must not happen while it is being built.
  void _scheduleSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final text = _format(widget.value);
      if (_controller.text != text) _controller.text = text;
    });
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pick() async {
    FocusScope.of(context).unfocus();
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.value ?? DateTime(today.year - kMinimumAge - 5, 1, 1),
      firstDate: DateTime(1900),
      lastDate: today,
      initialDatePickerMode: DatePickerMode.year,
      helpText: AppLocalizations.of(context).birthDateLabel,
    );
    if (picked == null || !mounted) return;
    _controller.text = _format(picked);
    widget.onChanged(picked);
    // Validate once the new value has been passed back down.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fieldKey.currentState?.validate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return TextFormField(
      key: _fieldKey,
      controller: _controller,
      readOnly: true,
      enabled: widget.enabled,
      onTap: _pick,
      validator: (_) => widget.validator(widget.value),
      decoration: InputDecoration(
        labelText: l10n.birthDateLabel,
        hintText: l10n.birthDateHint,
        helperText: l10n.birthDateHelper,
        suffixIcon: const Icon(Icons.calendar_today_rounded),
      ),
    );
  }
}
