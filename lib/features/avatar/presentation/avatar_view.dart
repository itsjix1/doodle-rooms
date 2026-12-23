import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../canvas/domain/stroke.dart';
import '../../canvas/rendering/stroke_geometry.dart';
import '../domain/avatar.dart';
import '../domain/avatar_drawing.dart';
import '../domain/avatar_preset.dart';
import '../rendering/avatar_frames.dart';
import '../rendering/avatar_presets.dart';

/// A user's round picture: their [avatar], or their [color] with the first
/// letter of [name] (a person without a name) when they have none. With [frame],
/// a decoration over its edge, which reaches beyond [size] by
/// [avatarFrameReach]: it takes no space and no taps, so the widgets around
/// have to leave room for it.
///
/// Says nothing to screen readers but the letter; the widgets around it do.
class AvatarView extends StatelessWidget {
  const AvatarView({
    super.key,
    required this.avatar,
    required this.color,
    required this.name,
    required this.size,
    this.border,
    this.frame,
  });

  final Avatar avatar;

  /// Behind the initial, and the paper of a drawn avatar.
  final Color color;
  final String name;
  final double size;
  final BoxBorder? border;

  /// Id of the frame the user wears, see [AvatarFrame].
  final String? frame;

  @override
  Widget build(BuildContext context) =>
      switch (AvatarFrame.shown(frame, size)) {
        final frame? => _Framed(frame: frame, child: _circle(context)),
        null => _circle(context),
      };

  Widget _circle(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: border,
    ),
    child: avatar.kind == AvatarKind.none
        ? _initial(context)
        : ClipOval(
            child: AvatarPicture(avatar: avatar, paper: color, size: size),
          ),
  );

  Widget _initial(BuildContext context) {
    final name = this.name.trim();
    final small = size < 32;
    if (name.isEmpty) {
      return Icon(
        Icons.person_rounded,
        color: AppColors.ink,
        size: small || size > 64 ? size * 0.6 : null,
      );
    }
    final textTheme = Theme.of(context).textTheme;
    final style = (size >= 48 ? textTheme.titleLarge : textTheme.titleMedium)
        ?.copyWith(color: AppColors.ink);
    return Text(
      name.characters.first,
      // In a small circle, or a large one, the letter follows its size.
      style: small || size > 64
          ? style?.copyWith(fontSize: size * 0.5, height: 1.2)
          : style,
      textScaler: small ? TextScaler.noScaling : null,
    );
  }
}

/// Draws [frame] over [child], as soon as its picture is there.
class _Framed extends StatefulWidget {
  const _Framed({required this.frame, required this.child});

  final AvatarFrame frame;
  final Widget child;

  @override
  State<_Framed> createState() => _FramedState();
}

class _FramedState extends State<_Framed> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(_Framed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame != widget.frame) _load();
  }

  Future<void> _load() async {
    final frame = widget.frame;
    if (AvatarFramePictures.of(frame) != null) return;
    await AvatarFramePictures.load(frame, DefaultAssetBundle.of(context));
    if (mounted && frame == widget.frame) setState(() {});
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: switch (AvatarFramePictures.of(widget.frame)) {
        final picture? => AvatarFramePainter(picture),
        null => null,
      },
      child: widget.child,
    ),
  );
}

/// The square picture of an [avatar] that is not [Avatar.none].
class AvatarPicture extends StatefulWidget {
  const AvatarPicture({
    super.key,
    required this.avatar,
    required this.paper,
    required this.size,
  });

  final Avatar avatar;
  final Color paper;
  final double size;

  @override
  State<AvatarPicture> createState() => _AvatarPictureState();
}

class _AvatarPictureState extends State<AvatarPicture> {
  /// The strokes of a drawn avatar, recorded once.
  ui.Picture? _ink;

  @override
  void didUpdateWidget(AvatarPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatar != widget.avatar) _forget();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _forget() {
    _ink?.dispose();
    _ink = null;
  }

  @override
  Widget build(BuildContext context) {
    final preset = widget.avatar.preset;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: preset != null
            ? _PresetPainter(preset)
            : _DrawnPainter(
                _ink ??= _record(widget.avatar.strokes),
                widget.paper,
              ),
      ),
    );
  }

  static ui.Picture _record(List<Stroke> strokes) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..clipRect(Offset.zero & kAvatarCanvas)
      // A layer of its own, so that the eraser takes ink and not the paper.
      ..saveLayer(Offset.zero & kAvatarCanvas, Paint());
    for (final stroke in strokes) {
      canvas.drawPath(
        strokePath(stroke),
        strokePaint(stroke.tool, stroke.color),
      );
    }
    canvas.restore();
    return recorder.endRecording();
  }
}

class _PresetPainter extends CustomPainter {
  const _PresetPainter(this.preset);

  final AvatarPreset preset;

  @override
  void paint(Canvas canvas, Size size) =>
      paintAvatarPreset(canvas, preset, size.width);

  @override
  bool shouldRepaint(_PresetPainter oldDelegate) =>
      oldDelegate.preset != preset;
}

class _DrawnPainter extends CustomPainter {
  const _DrawnPainter(this.ink, this.paper);

  final ui.Picture ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = paper)
      ..save()
      ..scale(size.width / kAvatarCanvas.width)
      ..drawPicture(ink)
      ..restore();
  }

  @override
  bool shouldRepaint(_DrawnPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.paper != paper;
}
