import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../canvas/application/board_canvas_session.dart';
import '../../canvas/presentation/canvas_tools.dart';
import '../../canvas/presentation/drawing_canvas.dart';
import '../../canvas/presentation/room_canvas_widgets.dart';
import '../../live/presentation/live_widgets.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'challenge_widgets.dart';
import 'picking_view.dart';

/// While a round is drawn: the clock, the idea, the canvas and its tools.
class DrawingView extends StatelessWidget {
  const DrawingView({
    super.key,
    required this.session,
    required this.round,
    required this.canvas,
    required this.run,
  });

  final ChallengeSession session;
  final ChallengeRound round;
  final BoardCanvasSession canvas;
  final RunChallengeAction run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              // As high as the button for more time, so that the canvas stays
              // where it is when the button appears.
              const SizedBox(height: kMinTouchTarget),
              // Large text keeps some room for the idea, which opens in full.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: CountdownPill(session: session),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: switch (round.prompt) {
                  final prompt? => _Prompt(candidate: prompt),
                  null => const SizedBox.shrink(),
                },
              ),
              if (!round.isVersus)
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.2,
                  child: _MoreTimeButton(session: session, run: run),
                ),
            ],
          ),
        ),
        Expanded(
          child: CanvasLoadView(
            session: canvas,
            builder: (context) => Stack(
              children: [
                Positioned.fill(
                  child: DrawingCanvas(
                    controller: canvas.canvas,
                    semanticLabel: l10n.canvasLabel,
                  ),
                ),
                if (session.live case final live?)
                  Positioned.fill(
                    child: RemoteCursorsLayer(
                      session: live,
                      controller: canvas.canvas,
                    ),
                  ),
                if (round.isVersus)
                  PositionedDirectional(
                    start: 12,
                    end: 12,
                    bottom: 6,
                    child: IgnorePointer(
                      child: _WhoIsDrawing(session: session),
                    ),
                  ),
                Positioned.fill(child: _TimeOverLayer(session: session)),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: CanvasTools(controller: canvas.canvas),
        ),
      ],
    );
  }
}

/// The idea over the canvas; tapping it shows it in full.
class _Prompt extends StatelessWidget {
  const _Prompt({required this.candidate});

  final ChallengeCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context).ideaText(candidate);
    return InkWell(
      borderRadius: AppRadius.smAll,
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: AppColors.background,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MoodChip(candidate: candidate),
                const SizedBox(height: 14),
                Text(
                  text,
                  textDirection: ideaDirection(text),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          text,
          textDirection: ideaDirection(text),
          textAlign: TextAlign.start,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
    );
  }
}

/// The time left, for everyone the same. Screen readers hear it when they
/// are on it, and on their own a minute and ten seconds before the end and
/// when it is over.
class CountdownPill extends StatelessWidget {
  const CountdownPill({super.key, required this.session});

  final ChallengeSession session;

  static String format(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: session.secondsLeft,
      builder: (context, left, _) {
        final seconds = left ?? 0;
        final urgent = seconds <= 10;
        final background = urgent
            ? AppColors.error
            : seconds <= 60
            ? AppColors.mustard
            : AppColors.surface;
        final foreground = urgent ? AppColors.white : AppColors.ink;
        // Changes three times only, so it is read out three times only.
        final announcement = switch (left) {
          null => '',
          0 => l10n.challengeTimeOver,
          <= 10 => l10n.challengeTenSecondsLeft,
          <= 60 => l10n.challengeOneMinuteLeft,
          _ => '',
        };
        return Stack(
          children: [
            Semantics(
              container: true,
              label: l10n.challengeTimeLeftLabel(seconds ~/ 60, seconds % 60),
              excludeSemantics: true,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: AppRadius.pillAll,
                  border: Border.all(
                    color: seconds <= 60 ? AppColors.ink : AppColors.outline,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.ltr,
                  children: [
                    Icon(Icons.timer_outlined, size: 18, color: foreground),
                    const SizedBox(width: 6),
                    Text(
                      format(seconds),
                      textDirection: TextDirection.ltr,
                      style: textTheme.titleMedium?.copyWith(
                        color: foreground,
                        height: 1.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (announcement.isNotEmpty)
              Positioned(
                left: 0,
                top: 0,
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: announcement,
                  child: const SizedBox.square(dimension: 1),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Votes for 5 more minutes. There in the last minutes of a team round, until
/// they were added.
class _MoreTimeButton extends StatelessWidget {
  const _MoreTimeButton({required this.session, required this.run});

  final ChallengeSession session;
  final RunChallengeAction run;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder(
      valueListenable: session.secondsLeft,
      builder: (context, left, _) {
        final round = session.round;
        if (round == null ||
            round.extended ||
            left == null ||
            left <= 0 ||
            left > kExtensionWindow.inSeconds) {
          return const SizedBox.shrink();
        }
        final members = session.members;
        final votes = members
            .where((m) => round.extensionVotes.contains(m.userId))
            .length;
        final voted = round.extensionVotes.contains(session.userId);
        return Padding(
          padding: const EdgeInsetsDirectional.only(start: 8),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.lavender,
              foregroundColor: AppColors.ink,
              disabledBackgroundColor: AppColors.lavender.withValues(
                alpha: 0.5,
              ),
              disabledForegroundColor: AppColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: voted || session.isBusy
                ? null
                : () => run(session.voteExtension()),
            child: Semantics(
              label: l10n.challengeMoreTimeLabel(
                kExtensionMinutes,
                votes,
                members.length,
              ),
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.challengeMoreTime(kExtensionMinutes),
                    style: const TextStyle(height: 1.2),
                  ),
                  if (votes > 0)
                    Text(
                      '$votes/${members.length}',
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(height: 1.2),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Versus mode: who else is drawing, or that nobody sees what is drawn here.
class _WhoIsDrawing extends StatelessWidget {
  const _WhoIsDrawing({required this.session});

  final ChallengeSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: session.drawingIds,
      builder: (context, ids, _) {
        final names = [
          for (final member in session.members)
            if (ids.contains(member.userId)) member.displayName,
        ];
        return Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.92),
              borderRadius: AppRadius.pillAll,
              border: Border.all(color: AppColors.outline),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Text(
                names.isEmpty
                    ? l10n.challengeSecret
                    : l10n.challengeDrawingNow(
                        names.length,
                        names.join(
                          Directionality.of(context) == TextDirection.rtl
                              ? '، '
                              : ', ',
                        ),
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Covers the canvas between the end of the time and the reveal.
class _TimeOverLayer extends StatelessWidget {
  const _TimeOverLayer({required this.session});

  final ChallengeSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: session.secondsLeft,
      builder: (context, left, _) => left != 0
          ? const SizedBox.shrink()
          : ColoredBox(
              color: AppColors.background.withValues(alpha: 0.85),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.challengeTimeOver,
                      style: textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.challengeTimeOverMessage,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
