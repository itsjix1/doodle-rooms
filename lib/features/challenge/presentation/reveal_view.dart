import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'challenge_widgets.dart';
import 'picking_view.dart';
import 'round_drawings.dart';

/// After a round: its drawings, the badges in versus mode, and the way to the
/// next round.
class RevealView extends StatelessWidget {
  const RevealView({
    super.key,
    required this.session,
    required this.round,
    required this.run,
  });

  final ChallengeSession session;
  final ChallengeRound round;
  final RunChallengeAction run;

  Future<void> _newRound(BuildContext context) async {
    final options = await showChallengeOptionsSheet(
      context,
      initial: round.options,
      newRound: round.number + 1,
    );
    if (options == null) return;
    await run(session.nextRound(options));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final last = round.number >= kMaxChallengeRounds;
    final note = textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    final ready = session.artOf(round.id)?.ready ?? false;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      round.isVersus
                          ? l10n.challengeRevealVersus
                          : l10n.challengeRevealTeam,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (round.prompt case final prompt?)
                    RoundPrompt(candidate: prompt),
                  const SizedBox(height: 14),
                  RoundDrawings(
                    session: session,
                    round: round,
                    onGiveBadge: session.isBusy
                        ? null
                        : (drawing) => showBadgeSheet(
                            context,
                            session: session,
                            drawing: drawing,
                            run: run,
                          ),
                  ),
                  if (round.isVersus && round.drawings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.challengeBadgesHint,
                      textAlign: TextAlign.center,
                      style: note,
                    ),
                  ],
                ],
              ),
              if (!round.isVersus && ready)
                const Positioned.fill(child: Confetti()),
            ],
          ),
        ),
        BottomActionBar(
          child: last || !session.isAdmin
              ? Text(
                  last
                      ? l10n.challengeLastRound(kMaxChallengeRounds)
                      : l10n.challengeWaitAdmin,
                  textAlign: TextAlign.center,
                  style: note,
                )
              : SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: challengePrimaryStyle(),
                    onPressed: session.isBusy ? null : () => _newRound(context),
                    icon: const Icon(Icons.replay_rounded),
                    label: Text(l10n.challengeNewRound),
                  ),
                ),
        ),
      ],
    );
  }
}

/// The idea that was drawn.
class RoundPrompt extends StatelessWidget {
  const RoundPrompt({super.key, required this.candidate});

  final ChallengeCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context).ideaText(candidate);
    return Column(
      children: [
        Text(
          text,
          textDirection: ideaDirection(text),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        MoodChip(candidate: candidate),
      ],
    );
  }
}

/// Paper confetti falling once over a finished team drawing. Nothing falls
/// when the platform asks for reduced motion.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  static const Duration duration = Duration(milliseconds: 2600);

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Confetti.duration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(painter: _ConfettiPainter(_controller)),
      ),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  static const _colors = [
    AppColors.pink,
    AppColors.mustard,
    AppColors.lavender,
    AppColors.teal,
    AppColors.orange,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    if (t == 0 || t == 1) return;
    // The same seed for every frame: each piece keeps its own way down.
    final random = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final delay = random.nextDouble() * 0.35;
      final speed = 0.8 + random.nextDouble() * 0.6;
      final x = random.nextDouble() * size.width;
      final sway = (random.nextDouble() - 0.5) * 60;
      final spin = random.nextDouble() * 12;
      final side = 6 + random.nextDouble() * 6;
      final own = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (own == 0) continue;
      paint.color = _colors[i % _colors.length].withValues(
        alpha: own > 0.75 ? (1 - own) * 4 : 1,
      );
      canvas
        ..save()
        ..translate(
          x + math.sin(own * 6 + i) * sway,
          -20 + own * speed * (size.height + 40),
        )
        ..rotate(own * spin)
        ..drawRect(
          Rect.fromCenter(center: Offset.zero, width: side, height: side * 0.6),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => false;
}
