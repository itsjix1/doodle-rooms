import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';

/// One step of [CoachMarks]: the element to point at and what to say.
class CoachMarkStep {
  const CoachMarkStep({required this.target, required this.message});

  /// Key of the element to highlight. A step whose element is not on
  /// screen shows its card without a spotlight.
  final GlobalKey target;
  final String message;
}

/// Guided tips over a screen: dims everything except a soft spotlight
/// around each step's element and shows a cream card next to it with
/// "Skip" and "Next" ("Got it" on the last step).
///
/// Place it over the whole screen (the last child of a full-size [Stack]).
/// Taps outside the card do nothing, so the tips are never dismissed by
/// accident. Movement between steps is skipped when the platform asks for
/// reduced motion.
class CoachMarks extends StatefulWidget {
  const CoachMarks({super.key, required this.steps, required this.onFinished})
    : assert(steps.length > 0);

  final List<CoachMarkStep> steps;

  /// The user tapped "Got it" on the last step, or "Skip".
  final VoidCallback onFinished;

  @override
  State<CoachMarks> createState() => _CoachMarksState();
}

class _CoachMarksState extends State<CoachMarks> {
  static const double _holePadding = 6;
  static const double _cardGap = 14;
  static const Duration _motion = Duration(milliseconds: 260);

  int _index = 0;

  /// The current step's element in this widget's coordinates; null until
  /// measured, or when it is not on screen.
  Rect? _hole;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(CoachMarks oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.steps.length) _index = widget.steps.length - 1;
  }

  /// Measures the target after this frame's layout, and again whenever it
  /// moves (rotation, the keyboard, a title that loads).
  void _scheduleMeasure() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hole = _measure();
      if (hole != _hole || !_measured) {
        setState(() {
          _hole = hole;
          _measured = true;
        });
      }
    });
  }

  Rect? _measure() {
    final overlay = context.findRenderObject();
    final target = widget.steps[_index].target.currentContext
        ?.findRenderObject();
    if (overlay is! RenderBox ||
        target is! RenderBox ||
        !target.attached ||
        !target.hasSize) {
      return null;
    }
    final topLeft = target.localToGlobal(Offset.zero, ancestor: overlay);
    // Kept on screen for elements at the edge (the menu button).
    return (topLeft & target.size)
        .inflate(_holePadding)
        .intersect((Offset.zero & overlay.size).deflate(2));
  }

  void _next() {
    if (_index == widget.steps.length - 1) {
      widget.onFinished();
      return;
    }
    setState(() {
      _index++;
      _measured = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final motion = reduceMotion ? Duration.zero : _motion;
    final hole = _hole;

    return BlockSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          // Card under the element when it is in the top half, above it
          // otherwise; centred when there is nothing to point at.
          final below = hole == null || hole.center.dy < size.height / 2;
          final card = _TipCard(
            key: ValueKey(_index),
            step: _index + 1,
            total: widget.steps.length,
            message: widget.steps[_index].message,
            onSkip: widget.onFinished,
            onNext: _next,
          );

          return Stack(
            children: [
              // Swallows every tap outside the card.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: hole == null
                      ? CustomPaint(
                          size: size,
                          painter: const _SpotlightPainter(hole: null),
                        )
                      // Glides from one element to the next.
                      : TweenAnimationBuilder<Rect?>(
                          tween: RectTween(end: hole),
                          duration: motion,
                          curve: Curves.easeOutCubic,
                          builder: (context, rect, _) => CustomPaint(
                            size: size,
                            painter: _SpotlightPainter(hole: rect),
                          ),
                        ),
                ),
              ),
              if (_measured && hole != null)
                Positioned(
                  left: 16,
                  right: 16,
                  top: below ? hole.bottom + _cardGap : null,
                  bottom: below ? null : size.height - hole.top + _cardGap,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: AnimatedSwitcher(duration: motion, child: card),
                    ),
                  ),
                )
              else if (_measured)
                Positioned.fill(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: card,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Dims the screen except for a rounded hole around [hole].
class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({required this.hole});

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final hole = this.hole;
    final shade = Paint()..color = AppColors.ink.withValues(alpha: 0.62);
    if (hole == null) {
      canvas.drawPath(screen, shade);
      return;
    }
    final spot = RRect.fromRectAndRadius(hole, const Radius.circular(18));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(spot)),
      shade,
    );
    // Soft pink ring around the spotlight.
    canvas.drawRRect(
      spot,
      Paint()
        ..color = AppColors.pink.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter oldDelegate) => oldDelegate.hole != hole;
}

class _TipCard extends StatelessWidget {
  const _TipCard({
    super.key,
    required this.step,
    required this.total,
    required this.message,
    required this.onSkip,
    required this.onNext,
  });

  final int step;
  final int total;
  final String message;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final last = step == total;

    return Material(
      color: AppColors.background,
      borderRadius: AppRadius.lgAll,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: l10n.tipsStepOf(step, total),
              excludeSemantics: true,
              child: Row(
                children: [
                  for (var i = 1; i <= total; i++)
                    Container(
                      width: i == step ? 18 : 6,
                      height: 6,
                      margin: const EdgeInsetsDirectional.only(end: 4),
                      decoration: BoxDecoration(
                        color: i == step ? AppColors.pink : AppColors.outline,
                        borderRadius: AppRadius.pillAll,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(message, style: textTheme.titleMedium),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (!last)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.mutedText,
                    ),
                    onPressed: onSkip,
                    child: Text(l10n.tipsSkip),
                  ),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pink,
                    foregroundColor: AppColors.ink,
                  ),
                  onPressed: onNext,
                  child: Text(last ? l10n.tipsDone : l10n.tipsNext),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
