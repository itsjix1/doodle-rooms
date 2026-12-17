import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/circle_icon_button.dart';
import '../../../../l10n/app_localizations.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.userName,
    this.avatarColor = AppColors.lavender,
    required this.hasUnreadNotifications,
    required this.onNotificationsPressed,
  });

  /// Null while the profile is loading or unavailable.
  final String? userName;
  final Color avatarColor;
  final bool hasUnreadNotifications;
  final VoidCallback onNotificationsPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = userName?.trim() ?? '';
    final hasName = name.isNotEmpty;

    return Row(
      children: [
        Semantics(
          container: true,
          image: true,
          label: hasName ? l10n.profileAvatarLabel(name) : l10n.navProfile,
          excludeSemantics: true,
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: avatarColor,
              shape: BoxShape.circle,
            ),
            child: hasName
                ? Text(name.characters.first, style: textTheme.titleLarge)
                : const Icon(Icons.person_rounded, color: AppColors.ink),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasName ? l10n.homeGreeting(name) : l10n.homeGreetingNoName,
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
        CircleIconButton(
          icon: Icons.notifications_none_rounded,
          semanticLabel: hasUnreadNotifications
              ? l10n.notificationsUnreadLabel
              : l10n.notificationsLabel,
          showBadge: hasUnreadNotifications,
          onPressed: onNotificationsPressed,
        ),
      ],
    );
  }
}
