import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../avatar/presentation/avatar_view.dart';
import '../../boards/domain/board.dart';
import '../../challenge/presentation/challenge_widgets.dart'
    show showChallengeSheet;
import '../../friends/domain/friends.dart';
import '../../friends/presentation/person_widgets.dart';
import '../application/progress_providers.dart';
import 'widgets/progress_widgets.dart';

/// Opens the profile of a member of a board both are on.
Future<void> showMemberProfile(BuildContext context, BoardMember member) =>
    showPersonProfile(context, Person.ofMember(member));

/// Opens the profile of a friend, or of a member of a board both are on.
Future<void> showPersonProfile(BuildContext context, Person person) =>
    showChallengeSheet<void>(
      context,
      builder: (_) => PersonProfile(person: person),
    );

/// Who somebody is: picture, title, level and the achievements they picked,
/// and what this user can do about them.
class PersonProfile extends ConsumerWidget {
  const PersonProfile({super.key, required this.person});

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(profileShowcaseProvider(person.userId));
    final profile = state.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Frames reach 20 beyond the avatar, and the sheet cuts off what is above.
        const SizedBox(height: 20),
        ExcludeSemantics(
          child: Center(
            child: AvatarView(
              avatar: person.avatar,
              color: person.avatarColor,
              name: person.displayName,
              size: 88,
              border: Border.all(color: AppColors.surface, width: 3),
              // Newer than what the room knows.
              frame: profile == null ? person.frame : profile.frame,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            person.displayName,
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
        ),
        WornTitle(
          profile == null ? person.title : profile.title,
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
                      ref.invalidate(profileShowcaseProvider(person.userId)),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          )
        else
          const Center(child: CircularProgressIndicator()),
        PersonActions(
          person: person,
          onGone: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
