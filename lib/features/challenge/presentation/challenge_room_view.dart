import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board_failure.dart';
import '../../boards/presentation/board_messages.dart';
import '../../boards/presentation/widgets/finish_vote_widgets.dart';
import '../../live/application/board_live_session.dart';
import '../../live/presentation/live_widgets.dart';
import '../../voice/application/voice_controller.dart';
import '../../voice/presentation/voice_strip.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'drawing_view.dart';
import 'picking_view.dart';
import 'reveal_view.dart';
import 'rounds_view.dart';

/// The room of a challenge board, under its members: whatever the current
/// round is at, or every round once the board is finished.
class ChallengeRoomView extends StatelessWidget {
  const ChallengeRoomView({
    super.key,
    required this.session,
    required this.isPrivate,
    required this.voice,
    required this.tips,
  });

  final ChallengeSession session;
  final bool isPrivate;
  final VoiceController? voice;
  final ChallengeTipTargets tips;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final notices = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (session.status == LiveStatus.reconnecting)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: LiveReconnectingPill(),
            ),
          if (voice case final voice?) VoiceStatusNotice(voice: voice),
        ],
      );
      if (session.readOnly) {
        return Column(
          children: [
            notices,
            Expanded(
              child: RoundsView(
                session: session,
                header: const BoardFinishedBanner(),
              ),
            ),
          ],
        );
      }
      return Stack(
        children: [
          Positioned.fill(child: _body(context)),
          PositionedDirectional(
            // Below the clock while there is one.
            top: session.canvas == null ? 8 : 64,
            start: 0,
            end: 0,
            child: notices,
          ),
        ],
      );
    },
  );

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final round = session.round;
    if (round == null) {
      if (session.loadState != ChallengeLoadState.failed) {
        return const Center(child: CircularProgressIndicator());
      }
      return PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.challengeLoadError,
        message: l10n.boardFailureMessage(
          session.loadFailure ?? BoardFailure.unknown,
        ),
        footer: FilledButton(
          onPressed: session.refresh,
          child: Text(l10n.retry),
        ),
      );
    }

    // Read now: the room may be gone when the answer comes.
    final messenger = ScaffoldMessenger.of(context);
    Future<void> run(Future<BoardFailure?> action) async {
      final failure = await action;
      if (failure == null || !messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.boardFailureMessage(failure))),
        );
    }

    final canvas = session.canvas;
    return switch (round.phase) {
      ChallengePhase.picking => PickingView(
        key: ValueKey(round.id),
        session: session,
        round: round,
        ownIdeas: isPrivate,
        run: run,
        tips: tips,
      ),
      ChallengePhase.drawing when canvas != null => DrawingView(
        key: ValueKey(round.id),
        session: session,
        round: round,
        canvas: canvas,
        run: run,
      ),
      ChallengePhase.drawing => const Center(
        child: CircularProgressIndicator(),
      ),
      ChallengePhase.reveal || ChallengePhase.done => RevealView(
        key: ValueKey(round.id),
        session: session,
        round: round,
        run: run,
      ),
    };
  }
}
