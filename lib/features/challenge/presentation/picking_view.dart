import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board_failure.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'add_idea_sheet.dart';
import 'challenge_widgets.dart';

/// Waits for something the user asked for and says when it did not work.
typedef RunChallengeAction = Future<void> Function(
  Future<BoardFailure?> action,
);

/// What the first-time tips point at while an idea is picked.
class ChallengeTipTargets {
  final idea = GlobalKey(debugLabel: 'challengeIdea');
  final change = GlobalKey(debugLabel: 'challengeChange');
  final ready = GlobalKey(debugLabel: 'challengeReady');
}

/// Before a round: the ideas to vote for, who is ready, and for admins the
/// settings and the start button.
class PickingView extends StatelessWidget {
  const PickingView({
    super.key,
    required this.session,
    required this.round,
    required this.ownIdeas,
    required this.run,
    required this.tips,
  });

  final ChallengeSession session;
  final ChallengeRound round;

  /// Members can write ideas (private boards only).
  final bool ownIdeas;
  final RunChallengeAction run;
  final ChallengeTipTargets tips;

  Future<void> _addIdea(BuildContext context) async {
    final request = await showAddIdeaSheet(context, ownIdeas: ownIdeas);
    if (request == null) return;
    await run(switch (request.text) {
      final text? => session.addOwnIdea(text),
      null => session.addCard(mood: request.mood),
    });
  }

  Future<void> _changeSettings(BuildContext context) async {
    final options = await showChallengeOptionsSheet(
      context,
      initial: round.options,
    );
    if (options == null || options == round.options) return;
    await run(session.setOptions(options));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final members = session.members;
    final enough = members.length >= kMinChallengeMembers;
    final ready = members.where((m) => round.ready.contains(m.userId)).length;
    final isReady = round.ready.contains(session.userId);
    final full = round.candidates.length >= kMaxChallengeCandidates;
    final busy = session.isBusy;
    final note = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              RoundInfoPills(
                round: round,
                trailing: session.isAdmin
                    ? IconButton.outlined(
                        tooltip: l10n.challengeSettings,
                        onPressed: busy ? null : () => _changeSettings(context),
                        icon: const Icon(Icons.tune_rounded, size: 20),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  l10n.challengePickTitle,
                  style: textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 12),
              if (round.candidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    l10n.challengeNoIdeas,
                    style: textTheme.bodyLarge,
                  ),
                ),
              for (final (index, candidate) in round.candidates.indexed)
                Padding(
                  key: ValueKey(candidate.id),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: IdeaCard(
                    key: index == 0 ? tips.idea : null,
                    candidate: candidate,
                    author: candidate.authorId == null
                        ? null
                        : l10n.nameOf(session.memberOf(candidate.authorId)),
                    winning:
                        round.candidates.length > 1 &&
                        round.prompt?.id == candidate.id,
                    voted: candidate.votes.contains(session.userId),
                    // With a single idea there is nothing to choose.
                    onVote: round.candidates.length < 2 || busy
                        ? null
                        : () => run(session.vote(candidate.id)),
                    showVotes: round.candidates.length > 1,
                  ),
                ),
              if (full)
                Text(
                  l10n.challengeIdeasFull(kMaxChallengeCandidates),
                  style: note,
                )
              else
                OutlinedButton.icon(
                  key: tips.change,
                  onPressed: busy ? null : () => _addIdea(context),
                  icon: const Icon(Icons.how_to_vote_outlined),
                  label: Text(l10n.challengeChangeIdea),
                ),
              if (round.candidates.length > 1) ...[
                const SizedBox(height: 10),
                Text(l10n.challengeTieNote, style: note),
              ],
            ],
          ),
        ),
        BottomActionBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  enough
                      ? '${l10n.challengeReadyCount(ready, members.length)}. '
                            '${l10n.challengeStartsWhenReady}'
                      : l10n.challengeNeedsMembers,
                  style: note,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                key: tips.ready,
                children: [
                  Expanded(
                    child: isReady
                        ? OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () => run(session.setReady(ready: false)),
                            icon: const Icon(Icons.hourglass_top_rounded),
                            label: Text(
                              l10n.challengeNotReady,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : FilledButton.icon(
                            style: challengePrimaryStyle(),
                            onPressed: busy
                                ? null
                                : () => run(session.setReady(ready: true)),
                            icon: const Icon(Icons.thumb_up_alt_rounded),
                            label: Text(
                              l10n.challengeReady,
                              textAlign: TextAlign.center,
                            ),
                          ),
                  ),
                  if (session.isAdmin) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy || !enough || round.candidates.isEmpty
                            ? null
                            : () => run(session.start()),
                        child: Text(
                          l10n.challengeStart,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An idea with its mood, who added it, and its votes.
class IdeaCard extends StatelessWidget {
  const IdeaCard({
    super.key,
    required this.candidate,
    required this.author,
    this.winning = false,
    this.voted = false,
    this.showVotes = false,
    this.onVote,
  });

  final ChallengeCandidate candidate;

  /// Null for the app's first card.
  final String? author;
  final bool winning;
  final bool voted;
  final bool showVotes;
  final VoidCallback? onVote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final text = l10n.ideaText(candidate);
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdAll,
        side: BorderSide(
          color: winning ? AppColors.ink : AppColors.outline,
          width: winning ? 2 : 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MoodChip(candidate: candidate),
                if (author case final author?)
                  Text(l10n.challengeAddedBy(author), style: muted),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              text,
              textDirection: ideaDirection(text),
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            if (showVotes) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.challengeVotes(candidate.votes.length),
                      style: muted,
                    ),
                  ),
                  if (voted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: AppColors.teal,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.challengeVoted,
                          style: textTheme.labelLarge?.copyWith(
                            color: AppColors.teal,
                          ),
                        ),
                        // As high as the button it takes the place of.
                        const SizedBox(height: 48),
                      ],
                    )
                  else
                    OutlinedButton(
                      onPressed: onVote,
                      child: Text(
                        l10n.challengeVote,
                        semanticsLabel: '${l10n.challengeVote}: $text',
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
