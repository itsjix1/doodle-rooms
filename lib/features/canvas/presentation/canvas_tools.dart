import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../progress/application/progress_providers.dart';
import '../../progress/presentation/progress_messages.dart';
import '../application/canvas_controller.dart';
import '../domain/canvas_space.dart';
import '../domain/stroke.dart';
import 'brush_preview.dart';
import 'canvas_palette.dart';
import 'color_picker_sheet.dart';
import 'shape_panel.dart';

/// The colour row and the dark tool bar under the canvas.
class CanvasTools extends StatelessWidget {
  const CanvasTools({super.key, required this.controller, this.brushes = true});

  final CanvasController controller;

  /// Whether there are brushes and shapes here. Drawn avatars have none.
  final bool brushes;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColorRow(controller: controller),
          const SizedBox(height: 4),
          DrawingToolbar(controller: controller, brushes: brushes),
        ],
      ),
    );
  }
}

/// The eight palette colours, the custom colour button and the eyedropper, in
/// one row that fits any phone width.
class ColorRow extends StatelessWidget {
  const ColorRow({super.key, required this.controller});

  final CanvasController controller;

  Future<void> _pickCustom(BuildContext context) async {
    final picked = await showColorPickerSheet(context, controller.color);
    if (picked != null) controller.setColor(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = controller.color;
    final erasing = controller.tool == StrokeTool.eraser;
    final custom = !isPaletteColor(current);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = math.min(
          kMinTouchTarget,
          constraints.maxWidth / (kDrawingPalette.length + 2),
        );
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final entry in kDrawingPalette)
              _Swatch(
                width: cell,
                color: entry.color,
                label: entry.name(l10n),
                selected:
                    !erasing && entry.color.toARGB32() == current.toARGB32(),
                onTap: () => controller.setColor(entry.color),
              ),
            _Swatch(
              width: cell,
              color: custom ? current : null,
              label: l10n.customColor,
              selected: !erasing && custom,
              onTap: () => _pickCustom(context),
            ),
            _EyedropperButton(controller: controller, width: cell),
          ],
        );
      },
    );
  }
}

/// The button that lets the finger pick a colour from the drawing; pink while
/// it does.
class _EyedropperButton extends StatelessWidget {
  const _EyedropperButton({required this.controller, required this.width});

  final CanvasController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    final isActive = controller.eyedropper.isActive;
    return Semantics(
      button: true,
      selected: isActive,
      label: AppLocalizations.of(context).pickColorFromDrawing,
      excludeSemantics: true,
      onTap: controller.toggleEyedropper,
      child: InkResponse(
        onTap: controller.toggleEyedropper,
        radius: width / 2 + 2,
        child: SizedBox(
          width: width,
          height: kMinTouchTarget,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: math.min(isActive ? 34 : 30, width),
              height: math.min(isActive ? 34 : 30, width),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive ? AppColors.pink : AppColors.surface,
                border: Border.all(
                  color: isActive ? AppColors.ink : AppColors.outline,
                  width: isActive ? 2.5 : 1.5,
                ),
              ),
              child: const Icon(
                Icons.colorize_rounded,
                size: 17,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.width,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double width;

  /// Null for the custom colour button before a custom colour is chosen.
  final Color? color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dot = selected ? 26.0 : 30.0;
    final fill = color;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: width / 2 + 2,
        child: SizedBox(
          width: width,
          height: kMinTouchTarget,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: math.min(34, width),
              height: math.min(34, width),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.ink : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: dot,
                height: dot,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: fill,
                  gradient: fill == null
                      ? const SweepGradient(
                          colors: [
                            Color(0xFFF07C9B),
                            Color(0xFFF5B947),
                            Color(0xFF7BC86C),
                            Color(0xFF4BA3E3),
                            Color(0xFF9B8CF0),
                            Color(0xFFF07C9B),
                          ],
                        )
                      : null,
                  border: Border.all(
                    color: fill == AppColors.white || fill == null
                        ? AppColors.outline
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: fill == null
                    ? const Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: AppColors.ink,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dark pill with the tools (pen, marker, eraser), the shapes, the brush size,
/// undo and redo. Matches the floating navigation bar.
///
/// Tapping the pen while it is in use opens its brushes, once the user has an
/// account. The shapes are for everyone.
class DrawingToolbar extends StatefulWidget {
  const DrawingToolbar({
    super.key,
    required this.controller,
    this.brushes = true,
  });

  final CanvasController controller;

  /// Whether there are brushes and shapes.
  final bool brushes;

  @override
  State<DrawingToolbar> createState() => _DrawingToolbarState();
}

class _DrawingToolbarState extends State<DrawingToolbar> {
  final LayerLink _link = LayerLink();

  /// What the bar has next to its buttons.
  static const double _rest = 2 * 8 + _Divider.width;

  /// The buttons are [kMinTouchTarget] wide, and 44 where the bar would not fit
  /// otherwise. Only a screen narrower than 360 makes them smaller still.
  static double _buttonSize(double maxWidth, int buttons) {
    final room = (maxWidth - _rest) / buttons;
    return room >= kMinTouchTarget ? kMinTouchTarget : math.min(44, room);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => CompositedTransformTarget(
      link: _link,
      child: _BarScope(
        link: _link,
        buttonSize: _buttonSize(constraints.maxWidth, widget.brushes ? 7 : 6),
        child: _build(context),
      ),
    ),
  );

  Widget _build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final brushes = widget.brushes;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: AppRadius.pillAll,
        boxShadow: [
          BoxShadow(
            color: Color(0x261E1E24),
            blurRadius: 24,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (brushes)
            _PenButton(controller: controller)
          else
            _ToolButton(
              controller: controller,
              tool: StrokeTool.pen,
              label: l10n.toolPen,
              icon: const Icon(Icons.edit_rounded),
            ),
          _ToolButton(
            controller: controller,
            tool: StrokeTool.marker,
            label: l10n.toolMarker,
            icon: const Icon(Icons.brush_rounded),
          ),
          _ToolButton(
            controller: controller,
            tool: StrokeTool.eraser,
            label: l10n.toolEraser,
            icon: const _EraserIcon(),
          ),
          if (brushes) _ShapeButton(controller: controller),
          _SizeButton(controller: controller),
          const _Divider(),
          _BarButton(
            label: l10n.undo,
            onPressed: controller.canUndo ? controller.undo : null,
            child: const Icon(Icons.undo_rounded),
          ),
          _BarButton(
            label: l10n.redo,
            onPressed: controller.canRedo ? controller.redo : null,
            child: const Icon(Icons.redo_rounded),
          ),
        ],
      ),
    );
  }
}

/// What the buttons of a bar need to know about it.
class _BarScope extends InheritedWidget {
  const _BarScope({
    required this.link,
    required this.buttonSize,
    required super.child,
  });

  /// The bar on the screen, for what opens above it.
  final LayerLink link;
  final double buttonSize;

  static _BarScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BarScope>()!;

  @override
  bool updateShouldNotify(_BarScope oldWidget) =>
      oldWidget.link != link || oldWidget.buttonSize != buttonSize;
}

class _Divider extends StatelessWidget {
  const _Divider();

  static const double width = _line + 2 * _margin;
  static const double _line = 1.5;
  static const double _margin = 4;

  @override
  Widget build(BuildContext context) => Container(
    width: _line,
    height: 24,
    margin: const EdgeInsets.symmetric(horizontal: _margin),
    color: AppColors.onInkMuted.withValues(alpha: 0.25),
  );
}

/// Round button on the dark bar; pink when [selected].
class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.onPressed,
    required this.child,
    this.selected,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  /// Null for buttons that are not toggles.
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected ?? false;
    final enabled = onPressed != null;
    final foreground = isSelected
        ? AppColors.ink
        : enabled
        ? AppColors.white
        : AppColors.onInkMuted.withValues(alpha: 0.35);

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: SizedBox.square(
          dimension: _BarScope.of(context).buttonSize,
          child: Material(
            color: isSelected ? AppColors.pink : Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: IconTheme.merge(
                data: IconThemeData(color: foreground, size: 24),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.controller,
    required this.tool,
    required this.label,
    required this.icon,
  });

  final CanvasController controller;
  final StrokeTool tool;
  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context) => _BarButton(
    label: label,
    selected: controller.tool == tool,
    onPressed: () => controller.setTool(tool),
    child: icon,
  );
}

/// The pen, and a popover with its brushes above the bar.
class _PenButton extends ConsumerStatefulWidget {
  const _PenButton({required this.controller});

  final CanvasController controller;

  @override
  ConsumerState<_PenButton> createState() => _PenButtonState();
}

class _PenButtonState extends ConsumerState<_PenButton> {
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();
  final Object _tapGroup = Object();

  void _hide() {
    if (_portal.isShowing) setState(_portal.hide);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final rewards = ref.watch(brushRewardsProvider);
    final inUse = controller.tool == StrokeTool.pen;
    // Shapes are drawn without the brush.
    final brush = controller.drawsShapes
        ? null
        : rewards.where((r) => r.id == controller.brush).firstOrNull;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: _link,
            targetAnchor: AlignmentDirectional.topStart.resolve(
              Directionality.of(context),
            ),
            followerAnchor: AlignmentDirectional.bottomStart.resolve(
              Directionality.of(context),
            ),
            offset: const Offset(0, -20),
            child: TapRegion(
              groupId: _tapGroup,
              onTapOutside: (_) => _hide(),
              child: BrushPanel(controller: controller, onPicked: _hide),
            ),
          ),
        ),
        child: TapRegion(
          groupId: _tapGroup,
          child: _BarButton(
            label: brush == null
                ? l10n.toolPen
                : l10n.toolPenWithBrush(l10n.rewardName(brush)),
            selected: inUse,
            onPressed: () {
              if (inUse && rewards.isNotEmpty) {
                setState(_portal.toggle);
              } else {
                controller.setTool(StrokeTool.pen);
              }
            },
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.edit_rounded),
                if (inUse && rewards.isNotEmpty)
                  const Positioned(
                    top: -11,
                    child: Icon(Icons.keyboard_arrow_up_rounded, size: 14),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the pen and the marker draw, and a popover with the choice above the
/// bar. It shows the chosen shape, and is only pink while a finger draws it: not
/// with the eraser.
class _ShapeButton extends StatefulWidget {
  const _ShapeButton({required this.controller});

  final CanvasController controller;

  @override
  State<_ShapeButton> createState() => _ShapeButtonState();
}

class _ShapeButtonState extends State<_ShapeButton> {
  final OverlayPortalController _portal = OverlayPortalController();
  final Object _tapGroup = Object();

  void _hide() {
    if (_portal.isShowing) setState(_portal.hide);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final shape = controller.shape;
    final bar = _BarScope.of(context).link;

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => Align(
        alignment: Alignment.topLeft,
        // Above the middle of the bar: it is nearly as wide.
        child: CompositedTransformFollower(
          link: bar,
          targetAnchor: Alignment.topCenter,
          followerAnchor: Alignment.bottomCenter,
          offset: const Offset(0, -12),
          child: TapRegion(
            groupId: _tapGroup,
            onTapOutside: (_) => _hide(),
            child: ShapePanel(controller: controller, onPicked: _hide),
          ),
        ),
      ),
      child: TapRegion(
        groupId: _tapGroup,
        child: _BarButton(
          label: shape == null
              ? l10n.toolShapes
              : l10n.toolShapesWithShape(shapeName(l10n, shape)),
          selected: controller.drawsShapes,
          onPressed: () => setState(_portal.toggle),
          child: shape == null
              ? const Icon(Icons.category_outlined)
              : ShapeIcon(shape: shape),
        ),
      ),
    );
  }
}

/// The brushes of the pen. Those that are locked are greyed out and say how to
/// unlock them.
class BrushPanel extends ConsumerWidget {
  const BrushPanel({
    super.key,
    required this.controller,
    required this.onPicked,
  });

  final CanvasController controller;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final progress = ref.watch(progressProvider).value;
    final rewards = ref.watch(brushRewardsProvider);

    void pick(String? brush) {
      controller.setBrush(brush);
      onPicked();
    }

    return Material(
      color: AppColors.surface,
      elevation: 6,
      shadowColor: const Color(0x401E1E24),
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 272,
          maxHeight: MediaQuery.sizeOf(context).height * 0.5,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _BrushTile(
                brush: null,
                name: l10n.brushPlain,
                selected: controller.brush == null,
                onTap: () => pick(null),
              ),
              for (final reward in rewards)
                _BrushTile(
                  key: ValueKey(reward.id),
                  brush: reward.id,
                  name: l10n.rewardName(reward),
                  selected: controller.brush == reward.id,
                  locked: reward.unlocked
                      ? null
                      : l10n.howToUnlock(reward, progress),
                  onTap: reward.unlocked ? () => pick(reward.id) : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrushTile extends StatelessWidget {
  const _BrushTile({
    super.key,
    required this.brush,
    required this.name,
    required this.selected,
    required this.onTap,
    this.locked,
  });

  final String? brush;
  final String name;
  final bool selected;

  /// How to unlock it; null when it is unlocked.
  final String? locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locked = this.locked;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: locked == null ? name : l10n.rewardLockedLabel(name, locked),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ColoredBox(
          color: selected ? const Color(0x33F07C9B) : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Opacity(
                  opacity: locked == null ? 1 : 0.35,
                  child: BrushPreview(brush: brush),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: textTheme.titleSmall?.copyWith(
                          color: locked == null ? null : AppColors.mutedText,
                        ),
                      ),
                      if (locked != null)
                        Text(
                          locked,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.mutedText,
                          ),
                        ),
                    ],
                  ),
                ),
                if (locked != null)
                  const Icon(
                    Icons.lock_rounded,
                    size: 18,
                    color: AppColors.mutedText,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the current brush size as a dot; opens a small popover with a
/// slider above the bar.
class _SizeButton extends StatefulWidget {
  const _SizeButton({required this.controller});

  final CanvasController controller;

  @override
  State<_SizeButton> createState() => _SizeButtonState();
}

class _SizeButtonState extends State<_SizeButton> {
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();
  final Object _tapGroup = Object();

  void _toggle() => setState(_portal.toggle);

  void _hide() {
    if (_portal.isShowing) setState(_portal.hide);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final width = controller.width;
    final dot = (4 + (width - 1) / (CanvasSpace.maxStrokeWidth - 1) * 20).clamp(
      4.0,
      24.0,
    );
    final erasing = controller.tool == StrokeTool.eraser;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.topCenter,
            followerAnchor: Alignment.bottomCenter,
            offset: const Offset(0, -20),
            child: TapRegion(
              groupId: _tapGroup,
              onTapOutside: (_) => _hide(),
              child: _SizePanel(controller: controller),
            ),
          ),
        ),
        child: TapRegion(
          groupId: _tapGroup,
          child: _BarButton(
            label: l10n.brushSize,
            selected: _portal.isShowing ? true : null,
            onPressed: _toggle,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: erasing ? Colors.transparent : controller.color,
                border: Border.all(
                  color: _portal.isShowing ? AppColors.ink : AppColors.white,
                  width: erasing || controller.color == AppColors.ink ? 2 : 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SizePanel extends StatelessWidget {
  const _SizePanel({required this.controller});

  final CanvasController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final width = controller.width;
        return Material(
          color: AppColors.surface,
          elevation: 6,
          shadowColor: const Color(0x401E1E24),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          child: SizedBox(
            width: 272,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.brushSize,
                          style: textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        width.round().toString(),
                        style: textTheme.titleSmall,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: width,
                          min: CanvasSpace.minStrokeWidth,
                          max: CanvasSpace.maxStrokeWidth,
                          activeColor: AppColors.ink,
                          inactiveColor: AppColors.outline,
                          thumbColor: AppColors.pink,
                          label: width.round().toString(),
                          semanticFormatterCallback: (v) =>
                              '${l10n.brushSize} ${v.round()}',
                          onChanged: controller.setWidth,
                        ),
                      ),
                      // Preview at about the size it draws at zoom 1.
                      SizedBox.square(
                        dimension: 40,
                        child: Center(
                          child: Container(
                            width: (width / 2).clamp(2.0, 40.0),
                            height: (width / 2).clamp(2.0, 40.0),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: controller.tool == StrokeTool.eraser
                                  ? AppColors.white
                                  : controller.color,
                              border: Border.all(color: AppColors.outline),
                            ),
                          ),
                        ),
                      ),
                    ],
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

/// An eraser: a tilted block with a lighter tip, drawn in the icon colour.
class _EraserIcon extends StatelessWidget {
  const _EraserIcon();

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    final size = icon.size ?? 24;
    return CustomPaint(
      size: Size.square(size),
      painter: _EraserPainter(icon.color ?? AppColors.white),
    );
  }
}

class _EraserPainter extends CustomPainter {
  const _EraserPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2 - s)
      ..rotate(-math.pi / 4);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 18 * s, height: 9 * s),
      Radius.circular(2.5 * s),
    );
    final outline = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s;
    canvas
      ..drawRRect(body, outline)
      // The tip, filled.
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(-9 * s, -4.5 * s, -2 * s, 4.5 * s),
          topLeft: Radius.circular(2.5 * s),
          bottomLeft: Radius.circular(2.5 * s),
        ),
        Paint()..color = color,
      )
      ..restore();
    // The line it leaves.
    canvas.drawLine(Offset(9 * s, 20.5 * s), Offset(20 * s, 20.5 * s), outline);
  }

  @override
  bool shouldRepaint(_EraserPainter oldDelegate) => oldDelegate.color != color;
}
