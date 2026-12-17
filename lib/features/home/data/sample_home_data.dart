// SAMPLE DATA: static placeholder content used only to build the home
// screen UI. Replace with real notification and board data once those
// features exist. The user's name now comes from their profile.

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/board_summary.dart';

/// Sample flag for the notification dot.
const bool sampleHasUnreadNotifications = true;

/// Sample boards for the "My active boards" section.
const List<BoardSummary> sampleActiveBoards = [
  BoardSummary(
    id: 'sample-1',
    title: 'قطط في الفضاء',
    memberCount: 4,
    minutesSinceEdit: 5,
    previewColor: AppColors.lavender,
    previewIcon: Icons.rocket_launch_rounded,
  ),
  BoardSummary(
    id: 'sample-2',
    title: 'رسومات الصيف',
    memberCount: 2,
    minutesSinceEdit: 12,
    previewColor: AppColors.mustard,
    previewIcon: Icons.wb_sunny_rounded,
  ),
];
