import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// The decorations around an avatar. The [id] is that of the reward (see
/// `supabase/migrations/*_achievements_rewards.sql` and `*_weekly_events.sql`).
enum AvatarFrame {
  pencil('frame_pencil'),
  dots('frame_dots'),
  petals('frame_petals'),
  sun('frame_sun'),
  zigzag('frame_zigzag'),
  scallop('frame_scallop'),
  confetti('frame_confetti'),
  aurora('frame_aurora'),
  bunting('frame_bunting');

  const AvatarFrame(this.id);

  final String id;

  /// Null for no frame, and for one of a newer version of the app.
  static AvatarFrame? byId(String? id) =>
      values.where((frame) => frame.id == id).firstOrNull;
}

/// How far a frame reaches beyond the avatar, as a part of its size.
const double kAvatarFrameReach = 0.13;

/// Draws a frame behind an avatar of the size of the canvas, reaching out by
/// [kAvatarFrameReach]. Nothing of the avatar is covered.
class AvatarFramePainter extends CustomPainter {
  const AvatarFramePainter(this.frame);

  final AvatarFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      // The avatar has a radius of 1, and a frame ends at about 1.26.
      ..scale(size.width / 2);
    switch (frame) {
      case AvatarFrame.pencil:
        _pencil(canvas);
      case AvatarFrame.dots:
        _dots(canvas);
      case AvatarFrame.petals:
        _petals(canvas);
      case AvatarFrame.sun:
        _sun(canvas);
      case AvatarFrame.zigzag:
        _zigzag(canvas);
      case AvatarFrame.scallop:
        _scallop(canvas);
      case AvatarFrame.confetti:
        _confetti(canvas);
      case AvatarFrame.aurora:
        _aurora(canvas);
      case AvatarFrame.bunting:
        _bunting(canvas);
    }
    canvas.restore();
  }

  static Offset _at(double turn, double radius) =>
      Offset.fromDirection(turn * 2 * math.pi - math.pi / 2, radius);

  static Paint _fill(Color color) => Paint()..color = color;

  static Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  /// Two loose loops, like drawn twice around a coin.
  static void _pencil(Canvas canvas) {
    for (final (phase, radius) in const [(0.0, 1.1), (2.1, 1.16)]) {
      final path = Path();
      const steps = 72;
      for (var i = 0; i <= steps; i++) {
        final turn = i / steps;
        final wobble =
            0.022 * math.sin(turn * 6 * math.pi + phase) +
            0.014 * math.sin(turn * 10 * math.pi + phase * 2);
        final p = _at(turn, radius + wobble);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, _line(AppColors.ink, 0.045));
    }
  }

  static void _dots(Canvas canvas) {
    const count = 16;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        _at(i / count, 1.14),
        i.isEven ? 0.1 : 0.06,
        _fill(i.isEven ? AppColors.pink : AppColors.mustard),
      );
    }
  }

  static void _petals(Canvas canvas) {
    const count = 12;
    for (var i = 0; i < count; i++) {
      canvas
        ..save()
        ..rotate(i / count * 2 * math.pi);
      final petal = Rect.fromCenter(
        center: const Offset(0, -1.03),
        width: 0.5,
        height: 0.44,
      );
      canvas
        ..drawOval(
          petal,
          _fill(i.isEven ? AppColors.pink : const Color(0xFFF7B3C5)),
        )
        ..restore();
    }
  }

  static void _sun(Canvas canvas) {
    const count = 18;
    final rays = Path();
    for (var i = 0; i < count; i++) {
      final long = i.isEven;
      rays.addPolygon([
        _at((i - 0.32) / count, 0.98),
        _at(i / count, long ? 1.26 : 1.15),
        _at((i + 0.32) / count, 0.98),
      ], true);
    }
    canvas
      ..drawPath(rays, _fill(AppColors.orange))
      ..drawCircle(Offset.zero, 1.06, _fill(AppColors.mustard));
  }

  static void _zigzag(Canvas canvas) {
    const teeth = 20;
    canvas
      ..drawPath(
        Path()..addPolygon([
          for (var i = 0; i < teeth * 2; i++)
            _at(i / (teeth * 2), i.isEven ? 1.25 : 1.1),
        ], true),
        _fill(AppColors.lavenderDark),
      )
      ..drawCircle(Offset.zero, 1.05, _fill(AppColors.lavender));
  }

  static void _scallop(Canvas canvas) {
    const count = 14;
    for (var i = 0; i < count; i++) {
      final center = _at(i / count, 1.05);
      canvas
        ..drawCircle(center, 0.2, _fill(AppColors.teal))
        ..drawCircle(center, 0.145, _fill(AppColors.white));
    }
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(_at(i / count, 1.12), 0.04, _fill(AppColors.teal));
    }
  }

  static void _confetti(Canvas canvas) {
    const colors = [
      AppColors.pink,
      AppColors.mustard,
      AppColors.teal,
      AppColors.lavenderDark,
      AppColors.orange,
    ];
    const count = 20;
    for (var i = 0; i < count; i++) {
      final center = _at(i / count, i % 3 == 0 ? 1.19 : 1.1);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(i * 1.9);
      final paint = _fill(colors[i % colors.length]);
      if (i % 4 == 3) {
        canvas.drawCircle(Offset.zero, 0.055, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: 0.17, height: 0.075),
          paint,
        );
      }
      canvas.restore();
    }
  }

  static void _aurora(Canvas canvas) {
    const ring = Rect.fromLTRB(-1.12, -1.12, 1.12, 1.12);
    canvas.drawOval(
      ring,
      _line(AppColors.teal, 0.2)
        ..shader = const SweepGradient(
          colors: [
            AppColors.teal,
            Color(0xFF7BC8B4),
            AppColors.lavenderDark,
            AppColors.pink,
            AppColors.lavenderDark,
            AppColors.teal,
          ],
        ).createShader(ring),
    );
    // Four-pointed glints on the ring.
    for (final (turn, size) in const [
      (0.12, 0.13),
      (0.45, 0.09),
      (0.8, 0.11),
    ]) {
      final center = _at(turn, 1.12);
      canvas.drawPath(
        Path()..addPolygon([
          for (var i = 0; i < 8; i++)
            center +
                Offset.fromDirection(
                  i * math.pi / 4,
                  i.isEven ? size : size * 0.3,
                ),
        ], true),
        _fill(AppColors.white),
      );
    }
  }

  /// Little flags on a string.
  static void _bunting(Canvas canvas) {
    const colors = [
      AppColors.teal,
      AppColors.mustard,
      AppColors.pink,
      AppColors.lavenderDark,
    ];
    const count = 16;
    for (var i = 0; i < count; i++) {
      canvas.drawPath(
        Path()..addPolygon([
          _at((i - 0.42) / count, 1.05),
          _at(i / count, 1.26),
          _at((i + 0.42) / count, 1.05),
        ], true),
        _fill(colors[i % colors.length]),
      );
    }
    canvas.drawCircle(Offset.zero, 1.05, _line(AppColors.ink, 0.045));
  }

  @override
  bool shouldRepaint(AvatarFramePainter oldDelegate) =>
      oldDelegate.frame != frame;
}
