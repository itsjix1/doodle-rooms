import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/canvas_space.dart';
import '../domain/stroke.dart';
import '../rendering/brush_stamps.dart';
import '../rendering/ink_frame.dart';
import '../rendering/ink_renderer.dart';
import '../rendering/stroke_painting.dart';

/// Finished strokes on white paper, as large as there is room.
///
/// They are kept as a picture, which is sharp at any size. A drawing that is
/// too heavy to be painted in every frame becomes an image, bit by bit.
class PaperDrawing extends StatelessWidget {
  const PaperDrawing({super.key, required this.strokes, this.zoom});

  final List<Stroke> strokes;

  /// Set when it is shown in something that zooms.
  final PaperZoom? zoom;

  /// A paper as wide as a phone has about a pixel for each logical unit.
  static bool _isHeavy(List<Stroke> strokes) => isHeavyInk(strokes, 1);

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: CanvasSpace.width / CanvasSpace.height,
    child: RepaintBoundary(
      child: _isHeavy(strokes)
          ? LayoutBuilder(
              builder: (context, constraints) => _ImagePaper(
                strokes: strokes,
                scale:
                    constraints.maxWidth /
                    CanvasSpace.width *
                    MediaQuery.devicePixelRatioOf(context),
                zoom: zoom,
              ),
            )
          : _PicturePaper(strokes: strokes),
    ),
  );
}

/// How a [PaperDrawing] is zoomed from outside.
class PaperZoom {
  const PaperZoom({required this.transformation, required this.visiblePart});

  final TransformationController transformation;

  /// The part of the paper that can be seen, in its own coordinates.
  final Rect Function(RenderBox paper) visiblePart;
}

/// A [PaperDrawing] to zoom into.
class ZoomablePaper extends StatefulWidget {
  const ZoomablePaper({super.key, required this.strokes, required this.label});

  final List<Stroke> strokes;

  /// What screen readers call it.
  final String label;

  @override
  State<ZoomablePaper> createState() => _ZoomablePaperState();
}

class _ZoomablePaperState extends State<ZoomablePaper> {
  final TransformationController _transformation = TransformationController();
  late final PaperZoom _zoom = PaperZoom(
    transformation: _transformation,
    visiblePart: _visiblePart,
  );

  Rect _visiblePart(RenderBox paper) {
    final view = context.findRenderObject()! as RenderBox;
    Offset onPaper(Offset point) =>
        paper.globalToLocal(view.localToGlobal(point));
    return Rect.fromPoints(
      onPaper(Offset.zero),
      onPaper(view.size.bottomRight(Offset.zero)),
    ).intersect(Offset.zero & paper.size);
  }

  @override
  void dispose() {
    _transformation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    maxScale: CanvasSpace.maxZoom,
    transformationController: _transformation,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Semantics(
          image: true,
          label: widget.label,
          child: PaperDrawing(strokes: widget.strokes, zoom: _zoom),
        ),
      ),
    ),
  );
}

class _PicturePaper extends StatefulWidget {
  const _PicturePaper({required this.strokes});

  final List<Stroke> strokes;

  @override
  State<_PicturePaper> createState() => _PicturePaperState();
}

class _PicturePaperState extends State<_PicturePaper> {
  late ui.Picture _picture = _record();

  ui.Picture _record() {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..clipRect(CanvasSpace.bounds)
      ..drawRect(CanvasSpace.bounds, ui.Paint()..color = AppColors.white)
      // Its own layer, so the eraser clears ink and not the paper.
      ..saveLayer(CanvasSpace.bounds, ui.Paint());
    for (final stroke in widget.strokes) {
      paintStroke(canvas, stroke);
    }
    canvas.restore();
    return recorder.endRecording();
  }

  void _recordAgain() {
    final old = _picture;
    _picture = _record();
    // The last frame may still use it.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _onStampsReady() {
    if (widget.strokes.any(needsStamps)) setState(_recordAgain);
  }

  @override
  void initState() {
    super.initState();
    BrushStamps.ready.addListener(_onStampsReady);
    if (widget.strokes.any(needsStamps)) unawaited(BrushStamps.load());
  }

  @override
  void didUpdateWidget(_PicturePaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.strokes, widget.strokes)) _recordAgain();
  }

  @override
  void dispose() {
    BrushStamps.ready.removeListener(_onStampsReady);
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PicturePainter(_picture));
}

class _PicturePainter extends CustomPainter {
  const _PicturePainter(this.picture);

  final ui.Picture picture;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / CanvasSpace.width)
      ..drawPicture(picture)
      ..restore();
  }

  @override
  bool shouldRepaint(_PicturePainter oldDelegate) =>
      oldDelegate.picture != picture;
}

typedef _Ink = ({ui.Image image, InkFrame frame});

class _ImagePaper extends StatefulWidget {
  const _ImagePaper({
    required this.strokes,
    required this.scale,
    required this.zoom,
  });

  final List<Stroke> strokes;

  /// Pixels per logical unit when it is not zoomed.
  final double scale;
  final PaperZoom? zoom;

  @override
  State<_ImagePaper> createState() => _ImagePaperState();
}

class _ImagePaperState extends State<_ImagePaper> {
  _Ink? _whole;

  /// The visible part at full resolution, once a zoom is over.
  _Ink? _detail;
  Timer? _zoomTimer;

  /// Which images are still wanted.
  int _wholeTurn = 0;
  int _detailTurn = 0;

  double get _zoomScale =>
      widget.zoom?.transformation.value.getMaxScaleOnAxis() ?? 1;

  @override
  void initState() {
    super.initState();
    widget.zoom?.transformation.addListener(_onZoom);
    unawaited(_paintWhole());
  }

  @override
  void didUpdateWidget(_ImagePaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoom != widget.zoom) {
      oldWidget.zoom?.transformation.removeListener(_onZoom);
      widget.zoom?.transformation.addListener(_onZoom);
    }
    if (!identical(oldWidget.strokes, widget.strokes) ||
        oldWidget.scale != widget.scale) {
      unawaited(_paintWhole());
      _onZoom();
    }
  }

  Future<void> _paintWhole() async {
    final turn = ++_wholeTurn;
    final frame = InkFrame(CanvasSpace.bounds, widget.scale);
    if (frame.isEmpty) return;
    bool isWanted() => mounted && turn == _wholeTurn;
    final image = await renderInk(widget.strokes, frame, isWanted: isWanted);
    if (image == null) return;
    if (!isWanted()) return image.dispose();
    setState(() {
      _whole?.image.dispose();
      _whole = (image: image, frame: frame);
    });
  }

  void _onZoom() {
    _zoomTimer?.cancel();
    _detailTurn++;
    if (_zoomScale > 1.05) {
      // When the fingers, and what they set in motion, are at rest.
      _zoomTimer = Timer(const Duration(milliseconds: 150), _paintDetail);
    } else if (_detail != null) {
      setState(_dropDetail);
    }
  }

  Future<void> _paintDetail() async {
    final turn = ++_detailTurn;
    final paper = context.findRenderObject()! as RenderBox;
    final visible = widget.zoom!.visiblePart(paper);
    if (visible.isEmpty) return;
    final unit = CanvasSpace.width / paper.size.width;
    final frame = InkFrame(
      Rect.fromPoints(visible.topLeft * unit, visible.bottomRight * unit),
      widget.scale * _zoomScale,
    );
    bool isWanted() => mounted && turn == _detailTurn;
    final image = await renderInk(widget.strokes, frame, isWanted: isWanted);
    if (image == null) return;
    if (!isWanted()) return image.dispose();
    setState(() {
      _dropDetail();
      _detail = (image: image, frame: frame);
    });
  }

  void _dropDetail() {
    _detail?.image.dispose();
    _detail = null;
  }

  @override
  void dispose() {
    widget.zoom?.transformation.removeListener(_onZoom);
    _zoomTimer?.cancel();
    _whole?.image.dispose();
    _dropDetail();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _ImagePainter([?_whole, ?_detail]),
    child: _whole == null
        ? const Center(
            child: SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          )
        : const SizedBox.expand(),
  );
}

class _ImagePainter extends CustomPainter {
  const _ImagePainter(this.inks);

  final List<_Ink> inks;

  @override
  void paint(Canvas canvas, Size size) {
    final paper = Paint()..color = AppColors.white;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, paper)
      ..scale(size.width / CanvasSpace.width);
    for (final (:image, :frame) in inks) {
      canvas.drawRect(frame.region, paper);
      frame.draw(canvas, image, frame.region);
    }
  }

  @override
  bool shouldRepaint(_ImagePainter oldDelegate) =>
      oldDelegate.inks.length != inks.length ||
      [for (final (i, ink) in inks.indexed) ink != oldDelegate.inks[i]]
          .contains(true);
}
