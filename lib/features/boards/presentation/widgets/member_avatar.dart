import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../avatar/presentation/avatar_view.dart';
import '../../../voice/presentation/speaking_ring.dart';
import '../../domain/board.dart';

/// The member's round picture (or their initial and colour), and a small
/// badge for admins. With [online] set, a green ring shows a member who is in
/// the room now and an absent one is dimmed. With [speaking] set, a
/// ring shows the member talking in voice. With [onTap], it is a button.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.member,
    this.size = 48,
    this.online,
    this.speaking = false,
    this.onTap,
  });

  final BoardMember member;
  final double size;

  /// Null: no presence shown.
  final bool? online;

  /// Talking in the room's voice chat now.
  final bool speaking;
  final VoidCallback? onTap;

  /// Ring around members who are in the room.
  static const Color onlineColor = Color(0xFF2E9E5B);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = member.displayName.trim();
    final badgeSize = size * 0.42;
    final base = member.isAdmin ? l10n.memberAdminLabel(name) : name;

    return Semantics(
      container: true,
      image: true,
      button: onTap != null ? true : null,
      onTap: onTap,
      excludeSemantics: true,
      // Talking in voice says more than presence, which may lag behind.
      label: switch (online) {
        _ when speaking => l10n.memberSpeakingLabel(base),
        true => l10n.memberOnlineLabel(base),
        false => l10n.memberOfflineLabel(base),
        null => base,
      },
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: online == false ? 0.45 : 1,
          duration: const Duration(milliseconds: 200),
          child: SpeakingRing(
            speaking: speaking,
            size: size,
            child: _avatar(name, badgeSize),
          ),
        ),
      ),
    );
  }

  Widget _avatar(String name, double badgeSize) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AvatarView(
            avatar: member.avatar,
            color: member.avatarColor,
            name: name,
            size: size,
            frame: member.frame,
            border: Border.all(
              color: online == true ? onlineColor : AppColors.surface,
              width: online == true ? 2.5 : 2,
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
    );
  }
}
