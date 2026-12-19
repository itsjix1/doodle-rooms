import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/presentation/board_messages.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'challenge_widgets.dart';
import 'reveal_view.dart';
import 'round_drawings.dart';

/// Opens [RoundsView] on its own screen, over the room.
Future<void> showRounds(BuildContext context, ChallengeSession session) {
  session.loadHistory();
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: l10n.closeScreen,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(l10n.challengeRounds),
          ),
          body: SafeArea(top: false, child: RoundsView(session: session)),
        );
      },
    ),
  );
}

/// Every round that was drawn, with its idea, drawings and badges: what a
/// finished challenge shows.
class RoundsView extends StatelessWidget {
  const RoundsView({super.key, required this.session, this.header});

  final ChallengeSession session;
  final Widget? header;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final rounds = session.history;
      if (session.historyFailure case final failure?) {
        return PlaceholderView(
          icon: Icons.cloud_off_rounded,
          title: l10n.challengeRoundsError,
          message: l10n.boardFailureMessage(failure),
          footer: FilledButton(
            onPressed: session.loadHistory,
            child: Text(l10n.retry),
          ),
        );
      }
      if (rounds == null) {
        return const Center(child: CircularProgressIndicator());
      }
      final header = this.header;
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: 1 + (rounds.isEmpty ? 1 : rounds.length),
        itemBuilder: (context, index) {
          if (index == 0) {
            return header == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Center(child: header),
                  );
          }
          if (rounds.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Text(
                l10n.challengeRoundsEmpty,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: AppColors.mutedText),
              ),
            );
          }
          final round = rounds[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 28),
            child: _RoundSection(
              key: ValueKey(round.id),
              session: session,
              round: round,
            ),
          );
        },
      );
    },
  );
}

/// One round; its drawings load when it is first scrolled to.
class _RoundSection extends StatefulWidget {
  const _RoundSection({super.key, required this.session, required this.round});

  final ChallengeSession session;
  final ChallengeRound round;

  @override
  State<_RoundSection> createState() => _RoundSectionState();
}

class _RoundSectionState extends State<_RoundSection> {
  @override
  void initState() {
    super.initState();
    if (widget.session.artOf(widget.round.id) == null) {
      widget.session.loadArt(widget.round);
    }
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.round;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: RoundInfoPills(round: round)),
        const SizedBox(height: 12),
        if (round.prompt case final prompt?) RoundPrompt(candidate: prompt),
        const SizedBox(height: 12),
        RoundDrawings(session: widget.session, round: round),
      ],
    );
  }
}
