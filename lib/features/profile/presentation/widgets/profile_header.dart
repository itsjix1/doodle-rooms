import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../avatar/presentation/avatar_view.dart';
import '../../../progress/presentation/widgets/progress_widgets.dart';

/// The user's picture and names, and the way to change them.
class ProfileHeader extends ConsumerWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(currentProfileProvider).value;
    if (profile == null) return const SizedBox(height: 72);
    return Row(
      children: [
        Semantics(
          container: true,
          image: true,
          label: l10n.profileAvatarLabel(profile.displayName),
          excludeSemantics: true,
          child: AvatarView(
            avatar: profile.avatar,
            color: profile.avatarColor,
            name: profile.displayName,
            size: 72,
            frame: profile.frame,
            border: Border.all(color: AppColors.surface, width: 2),
          ),
        ),
        // Frames reach 16 beyond the avatar.
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile.displayName,
                style: textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              WornTitle(profile.title),
              Text(
                '@${profile.username}',
                textDirection: TextDirection.ltr,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () => context.push(AppRoutes.account),
          child: Text(l10n.accountEdit),
        ),
      ],
    );
  }
}
