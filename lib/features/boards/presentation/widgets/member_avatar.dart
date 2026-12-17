import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/board.dart';

/// Round avatar with the member's initial and colour, and a small badge
/// for admins.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.member, this.size = 48});

  final BoardMember member;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = member.displayName.trim();
    final badgeSize = size * 0.42;

    return Semantics(
      container: true,
      image: true,
      excludeSemantics: true,
      label: member.isAdmin ? l10n.memberAdminLabel(name) : name,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: member.avatarColor,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 2),
              ),
              child: name.isEmpty
                  ? const Icon(Icons.person_rounded, color: AppColors.ink)
                  : Text(
                      name.characters.first,
                      style:
                          (size >= 48
                                  ? textTheme.titleLarge
                                  : textTheme.titleMedium)
                              ?.copyWith(color: AppColors.ink),
                    ),
            ),
            if (member.isAdmin)
              // Top corner: Arabic initials sit low and would be covered.
              PositionedDirectional(
                top: -4,
                end: -4,
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    color: AppColors.mustard,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 1.5),
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    size: badgeSize * 0.65,
                    color: AppColors.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
