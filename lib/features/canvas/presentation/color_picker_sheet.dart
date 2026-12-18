import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/stroke.dart';

/// Opens the custom colour picker; resolves to the chosen colour, or null
/// when dismissed.
Future<Color?> showColorPickerSheet(BuildContext context, Color initial) {
  return showModalBottomSheet<Color>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => ColorPickerSheet(initial: initial),
  );
}

/// Saturation and brightness square plus a hue bar.
class ColorPickerSheet extends StatefulWidget {
  const ColorPickerSheet({super.key, required this.initial});

  final Color initial;

  @override
  State<ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<ColorPickerSheet> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial.withAlpha(0xFF));

  void _update(HSVColor hsv) => setState(() => _hsv = hsv);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final color = _hsv.toColor();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.colorPickerTitle, style: textTheme.titleLarge),
            const SizedBox(height: 16),
            // Gradients and drags read left to right in every language.
            Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1.7,
                    child: _ShadeSquare(
                      hsv: _hsv,
                      label: l10n.colorPickerShade,
                      onChanged: _update,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _HueBar(
                    hsv: _hsv,
                    label: l10n.colorPickerHue,
                    onChanged: _update,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.outline, width: 2),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  colorToHex(color),
                  textDirection: TextDirection.ltr,
                  style: textTheme.titleMedium,
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(color),
                  child: Text(l10n.colorPickerDone),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShadeSquare extends StatelessWidget {
  const _ShadeSquare({
    required this.hsv,
    required this.label,
    required this.onChanged,
  });

  final HSVColor hsv;
  final String label;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        void pick(Offset p) => onChanged(
          hsv
              .withSaturation((p.dx / size.width).clamp(0.0, 1.0))
              .withValue(1 - (p.dy / size.height).clamp(0.0, 1.0)),
        );
        final thumb = Offset(
          hsv.saturation * size.width,
          (1 - hsv.value) * size.height,
        );

        // Increase and decrease change the brightness, the way a screen
        // reader user would expect "lighter" and "darker" to work.
        String describe(HSVColor c) =>
            '${(c.saturation * 100).round()}%, ${(c.value * 100).round()}%';
        final lighter = hsv.withValue((hsv.value + 0.1).clamp(0.0, 1.0));
        final darker = hsv.withValue((hsv.value - 0.1).clamp(0.0, 1.0));

        return Semantics(
          slider: true,
          label: label,
          value: describe(hsv),
          increasedValue: describe(lighter),
          decreasedValue: describe(darker),
          onIncrease: () => onChanged(lighter),
          onDecrease: () => onChanged(darker),
          child: GestureDetector(
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: ClipRRect(
              borderRadius: AppRadius.smAll,
              child: CustomPaint(
                painter: _ShadePainter(hue: hsv.hue),
                child: Stack(
                  children: [
                    Positioned(
                      left: thumb.dx - 12,
                      top: thumb.dy - 12,
                      child: _Thumb(color: hsv.toColor()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter({required this.hue});

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white, HSVColor.fromAHSV(1, hue, 1, 1).toColor()],
          ).createShader(rect),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(rect),
      );
  }

  @override
  bool shouldRepaint(_ShadePainter oldDelegate) => oldDelegate.hue != hue;
}

class _HueBar extends StatelessWidget {
  const _HueBar({
    required this.hsv,
    required this.label,
    required this.onChanged,
  });

  final HSVColor hsv;
  final String label;
  final ValueChanged<HSVColor> onChanged;

  static const double _height = 32;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void pick(Offset p) =>
            onChanged(hsv.withHue((p.dx / width).clamp(0.0, 1.0) * 359.9));
        final up = hsv.withHue((hsv.hue + 10) % 360);
        final down = hsv.withHue((hsv.hue + 350) % 360);

        return Semantics(
          slider: true,
          label: label,
          value: '${hsv.hue.round()}°',
          increasedValue: '${up.hue.round()}°',
          decreasedValue: '${down.hue.round()}°',
          onIncrease: () => onChanged(up),
          onDecrease: () => onChanged(down),
          child: GestureDetector(
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: SizedBox(
              height: kMinInteractiveDimension,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: _height,
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.pillAll,
                      gradient: LinearGradient(
                        colors: [
                          for (var h = 0; h <= 360; h += 60)
                            HSVColor.fromAHSV(1, h % 360, 1, 1).toColor(),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: hsv.hue / 360 * width - 12,
                    child: _Thumb(
                      color: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                    ),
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

class _Thumb extends StatelessWidget {
  const _Thumb({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x401E1E24), blurRadius: 6)],
      ),
    );
  }
}
