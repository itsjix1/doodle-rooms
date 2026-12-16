import 'package:material_ui/material_ui.dart';

/// Lightweight view of a board shown in lists.
class BoardSummary {
  const BoardSummary({
    required this.id,
    required this.title,
    required this.memberCount,
    required this.minutesSinceEdit,
    required this.previewColor,
    required this.previewIcon,
  });

  final String id;
  final String title;
  final int memberCount;
  final int minutesSinceEdit;
  final Color previewColor;
  final IconData previewIcon;
}
