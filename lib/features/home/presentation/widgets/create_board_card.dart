import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../core/widgets/pill_label.dart';
import '../../../../l10n/app_localizations.dart';

/// Large pink call-to-action card for starting a new board.
class CreateBoardCard extends StatelessWidget {
  const CreateBoardCard({super.key, required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.pink,
        borderRadius: AppRadius.xlAll,
      ),
      child: Stack(
        children: [
          // Decorative doodle in the background.
          const PositionedDirectional(
            top: -28,
            end: -20,
            child: ExcludeSemantics(
              child: Icon(
                Icons.gesture_rounded,
                size: 140,
                color: Color(0x1F1E1E24),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PillLabel(
                        text: l10n.createBoardTag,
                        icon: Icons.auto_awesome_rounded,
                      ),
                      const SizedBox(height: 40),
                      Text(
                        l10n.createBoardTitle,
                        style: textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                CircleIconButton(
                  icon: Icons.add_rounded,
                  iconSize: 30,
                  size: 60,
                  backgroundColor: AppColors.ink,
                  foregroundColor: AppColors.white,
                  semanticLabel: l10n.createBoardButtonLabel,
                  onPressed: onCreate,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
