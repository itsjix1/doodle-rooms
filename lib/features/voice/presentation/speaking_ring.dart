import 'package:material_ui/material_ui.dart';

/// A ring around an avatar while its member speaks. It breathes in and
/// out, or stays still when the system asks for less motion.
class SpeakingRing extends StatefulWidget {
  const SpeakingRing({
    super.key,
    required this.speaking,
    required this.size,
    required this.child,
  });

  final bool speaking;

  /// The avatar's size; the ring is drawn just outside it.
  final double size;
  final Widget child;

  static const Color color = Color(0xFF2E9E5B);

  @override
  State<SpeakingRing> createState() => _SpeakingRingState();
}

class _SpeakingRingState extends State<SpeakingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(SpeakingRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.speaking && !_reduceMotion) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: widget.speaking
          ? _RingPainter(animation: _pulse, size: widget.size)
          : null,
      child: widget.child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.animation, required this.size})
    : super(repaint: animation);

  final Animation<double> animation;
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    final t = Curves.easeInOut.transform(animation.value);
    final center = Offset(size / 2, size / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 - t
      ..color = SpeakingRing.color.withValues(alpha: 1 - t * 0.45);
    canvas.drawCircle(center, size / 2 + 2 + t * 2.5, paint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.size != size || oldDelegate.animation != animation;
}
