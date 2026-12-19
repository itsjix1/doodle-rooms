import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board.dart';
import '../domain/challenge.dart';

/// Localized text for challenges.
extension ChallengeMessages on AppLocalizations {
  String challengeModeName(ChallengeMode mode) => switch (mode) {
    ChallengeMode.team => challengeModeTeam,
    ChallengeMode.versus => challengeModeVersus,
  };

  String challengeModeHint(ChallengeMode mode) => switch (mode) {
    ChallengeMode.team => challengeModeTeamHint,
    ChallengeMode.versus => challengeModeVersusHint,
  };

  String moodName(PromptMood mood) => switch (mood) {
    PromptMood.eerie => moodEerie,
    PromptMood.cozy => moodCozy,
    PromptMood.nostalgic => moodNostalgic,
    PromptMood.twist => moodTwist,
  };

  String badgeName(ChallengeBadge badge) => switch (badge) {
    ChallengeBadge.creative => badgeCreative,
    ChallengeBadge.colors => badgeColors,
    ChallengeBadge.funny => badgeFunny,
    ChallengeBadge.closest => badgeClosest,
  };

  /// App ideas are in the language of the app, own ideas as written.
  String ideaText(ChallengeCandidate candidate) =>
      candidate.text(localeName.split('_').first);

  /// Name of [member], who may have left since.
  String nameOf(BoardMember? member) => member?.displayName ?? formerMember;
}

IconData challengeModeIcon(ChallengeMode mode) => switch (mode) {
  ChallengeMode.team => Icons.groups_rounded,
  ChallengeMode.versus => Icons.compare_rounded,
};

/// The direction an idea reads in: an own idea may be in another language
/// than the app.
TextDirection ideaDirection(String text) =>
    intl.Bidi.detectRtlDirectionality(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// The mood of an idea, or that a member wrote it.
class MoodChip extends StatelessWidget {
  const MoodChip({super.key, required this.candidate});

  final ChallengeCandidate candidate;

  static Color colorOf(PromptMood? mood) => switch (mood) {
    PromptMood.eerie => AppColors.lavender,
    PromptMood.cozy => const Color(0xFFCFE6C8),
    PromptMood.nostalgic => const Color(0xFFCDE3F2),
    PromptMood.twist => AppColors.mustard,
    null => AppColors.pink,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mood = candidate.mood;
    final label = mood == null ? l10n.challengeOwnIdeaTag : l10n.moodName(mood);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: PillLabel(
        text: '$label ${mood?.emoji ?? '💡'}',
        backgroundColor: colorOf(mood),
      ),
    );
  }
}

/// Mode and time of a round.
class RoundInfoPills extends StatelessWidget {
  const RoundInfoPills({super.key, required this.round, this.trailing});

  final ChallengeRound round;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PillLabel(
          text: l10n.challengeRound(round.number),
          backgroundColor: AppColors.ink,
          foregroundColor: AppColors.white,
        ),
        PillLabel(
          text: l10n.challengeModeName(round.mode),
          icon: challengeModeIcon(round.mode),
        ),
        PillLabel(
          text: l10n.challengeMinutes(round.minutes),
          icon: Icons.timer_outlined,
        ),
        ?trailing,
      ],
    );
  }
}

/// Chooses the mode and the minutes of a round.
class ChallengeOptionsPicker extends StatelessWidget {
  const ChallengeOptionsPicker({
    super.key,
    required this.options,
    required this.onChanged,
  });

  final ChallengeOptions options;

  /// Null while nothing can be changed.
  final ValueChanged<ChallengeOptions>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final onChanged = this.onChanged;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        header: true,
        child: Text(text, style: textTheme.titleMedium),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        label(l10n.challengeModeLabel),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final mode in ChallengeMode.values) ...[
                if (mode != ChallengeMode.values.first)
                  const SizedBox(width: 10),
                Expanded(
                  child: _ModeCard(
                    mode: mode,
                    selected: mode == options.mode,
                    onTap: onChanged == null
                        ? null
                        : () => onChanged(options.copyWith(mode: mode)),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        label(l10n.challengeTimeLabel),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final minutes in kChallengeMinutes)
              ButtonSegment(
                value: minutes,
                label: Text(l10n.challengeMinutes(minutes)),
              ),
          ],
          selected: {options.minutes},
          onSelectionChanged: onChanged == null
              ? null
              : (selection) =>
                    onChanged(options.copyWith(minutes: selection.first)),
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ChallengeMode mode;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: selected ? AppColors.pink : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.smAll,
          side: BorderSide(
            color: selected ? AppColors.ink : AppColors.outline,
            width: selected ? 2 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(challengeModeIcon(mode), color: AppColors.ink),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.challengeModeName(mode),
                        style: textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.challengeModeHint(mode),
                  style: textTheme.bodySmall?.copyWith(
                    color: selected ? AppColors.ink : AppColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A sheet in the style of the app; scrolls when the keyboard needs the
/// room.
Future<T?> showChallengeSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
  ),
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: builder(context),
    ),
  ),
);

/// Mode and time for the next round ([newRound]), or for the one that is
/// about to start. Null when dismissed.
Future<ChallengeOptions?> showChallengeOptionsSheet(
  BuildContext context, {
  required ChallengeOptions initial,
  int? newRound,
}) {
  var options = initial;
  return showChallengeSheet<ChallengeOptions>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      final textTheme = Theme.of(context).textTheme;
      return StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              newRound == null
                  ? l10n.challengeSettings
                  : l10n.challengeNewRound,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ChallengeOptionsPicker(
              options: options,
              onChanged: (value) => setState(() => options = value),
            ),
            const SizedBox(height: 16),
            if (newRound == null) ...[
              Text(
                l10n.challengeSettingsNote,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: () => Navigator.of(context).pop(options),
              child: Text(
                newRound == null
                    ? l10n.challengeSettingsSave
                    : l10n.challengeNewRoundOpen(newRound),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Style of the main button of a step: pink, full size.
ButtonStyle challengePrimaryStyle() => FilledButton.styleFrom(
  backgroundColor: AppColors.pink,
  foregroundColor: AppColors.ink,
  disabledBackgroundColor: AppColors.pink.withValues(alpha: 0.4),
  disabledForegroundColor: AppColors.ink.withValues(alpha: 0.55),
  minimumSize: const Size(64, kMinTouchTarget + 4),
);
