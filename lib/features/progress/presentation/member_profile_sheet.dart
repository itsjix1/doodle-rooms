import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../boards/domain/board.dart';
import '../../challenge/presentation/challenge_widgets.dart'
    show showChallengeSheet;
import '../application/progress_providers.dart';
import 'widgets/progress_widgets.dart';

/// Opens the profile of a member of a board both are on.
Future<void> showMemberProfile(BuildContext context, BoardMember member) =>
    showChallengeSheet<void>(
      context,
      builder: (_) => MemberProfile(member: member),
    );

/// Who a member is: picture, title, level and the achievements they picked.
class MemberProfile extends ConsumerWidget {
  const MemberProfile({super.key, required this.member});

  final BoardMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(profileShowcaseProvider(member.userId));
    final profile = state.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: Center(
            child: AvatarView(
              avatar: member.avatar,
              color: member.avatarColor,
              name: member.displayName,
              size: 88,
              border: Border.all(color: AppColors.surface, width: 3),
              // Newer than what the room knows.
              frame: profile == null ? member.frame : profile.frame,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(
            member.displayName,
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
        ),
        WornTitle(
          profile == null ? member.title : profile.title,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        if (profile != null) ...[
          LevelBar(level: profile.level),
          if (profile.achievements.isNotEmpty) ...[
            const SizedBox(height: 20),
            ShowcaseRow(achievements: profile.achievements),
          ],
        ] else if (state.hasError && !state.isLoading)
          Center(
            child: Column(
              children: [
                Text(l10n.memberProfileError),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(profileShowcaseProvider(member.userId)),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          )
        else
          const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 8),
      ],
    );
  }
}
