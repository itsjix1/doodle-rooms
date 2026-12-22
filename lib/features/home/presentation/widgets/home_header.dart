import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../avatar/domain/avatar.dart';
import '../../../avatar/presentation/avatar_view.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.userName,
    this.isGuest = false,
    this.avatar = Avatar.none,
    this.avatarColor = AppColors.lavender,
    this.frame,
    this.waitingCount = 0,
    this.onFriendsPressed,
    this.unreadNotifications = 0,
    required this.onNotificationsPressed,
  });

  /// Null while the profile is loading or unavailable.
  final String? userName;

  /// Shows the guest greeting and a generic avatar.
  final bool isGuest;
  final Avatar avatar;
  final Color avatarColor;

  /// Id of the frame the user wears.
  final String? frame;

  /// Friend requests and invites that wait for an answer.
  final int waitingCount;

  /// Null for guests, who get no button.
  final VoidCallback? onFriendsPressed;
  final int unreadNotifications;
  final VoidCallback onNotificationsPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = isGuest ? '' : userName?.trim() ?? '';
    final hasName = name.isNotEmpty;
    final String greeting;
    final String avatarLabel;
    if (isGuest) {
      greeting = l10n.homeGreetingGuest;
      avatarLabel = l10n.guestAvatarLabel;
    } else if (hasName) {
      greeting = l10n.homeGreeting(name);
      avatarLabel = l10n.profileAvatarLabel(name);
    } else {
      greeting = l10n.homeGreetingNoName;
      avatarLabel = l10n.navProfile;
    }

    return Row(
      children: [
        Semantics(
          container: true,
          image: true,
          label: avatarLabel,
          excludeSemantics: true,
          child: AvatarView(
            avatar: avatar,
            color: avatarColor,
            name: name,
            size: 52,
            frame: frame,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                l10n.homeSubtitle,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (onFriendsPressed != null) ...[
          CircleIconButton(
            icon: Icons.group_outlined,
            semanticLabel: waitingCount > 0
                ? l10n.friendsWaitingLabel(waitingCount)
                : l10n.friendsTitle,
            badgeCount: waitingCount,
            onPressed: onFriendsPressed,
          ),
          const SizedBox(width: 8),
        ],
        CircleIconButton(
          icon: Icons.notifications_none_rounded,
          semanticLabel: unreadNotifications > 0
              ? l10n.notificationsUnreadLabel(unreadNotifications)
              : l10n.notificationsLabel,
          badgeCount: unreadNotifications,
          onPressed: onNotificationsPressed,
        ),
      ],
    );
  }
}
