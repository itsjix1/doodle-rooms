import 'dart:math' as math;
import 'dart:ui';

/// The logical drawing surface shared by every device.
///
/// Strokes are stored in these units; each device maps them to its screen
/// with a [CanvasViewport], so a drawing looks the same everywhere. The
/// limits match the database (`*_create_board_strokes.sql`).
abstract final class CanvasSpace {
  static const double width = 1080;
  static const double height = 1440;
  static const Size size = Size(width, height);
  static const Rect bounds = Rect.fromLTWH(0, 0, width, height);

  /// How far outside [bounds] a point may lie, so a stroke that runs off
  /// the edge keeps its shape (half the widest brush).
  static const double margin = 40;

  static const double minStrokeWidth = 1;
  static const double maxStrokeWidth = 80;

  /// Most values (x and y each count) in one stroke's flat point list.
  static const int maxPointValues = 4000;

  static const double minZoom = 1;
  static const double maxZoom = 5;
}

/// Where the canvas sits on screen: the size of the view, the zoom and the
/// pan. Immutable; every change returns a new viewport, clamped so the
/// canvas can never be dragged off screen.
///
/// At zoom 1 the canvas fits inside the view (minus [inset] on each side)
/// and is centered. [origin] is the screen position of the logical point
/// (0, 0).
class CanvasViewport {
  CanvasViewport({
    required Size size,
    double inset = 0,
    Size canvasSize = CanvasSpace.size,
  }) : this._(canvasSize, size, inset, CanvasSpace.minZoom, Offset.zero);

  CanvasViewport._(
    this.canvasSize,
    this.size,
    this.inset,
    this.zoom,
    Offset wanted,
  ) : origin = _clampOrigin(canvasSize, size, inset, zoom, wanted);

  /// Size of the canvas in logical units: that of a board, or another one
  /// for drawings that are not on a board.
  final Size canvasSize;

  /// Size of the view on screen, in logical pixels.
  final Size size;

  /// Free space kept around the canvas at zoom 1, and the most the canvas
  /// edge can move inwards when zoomed in.
  final double inset;

  /// 1 (the canvas fits the view) to [CanvasSpace.maxZoom].
  final double zoom;

  /// Screen position of the canvas's top-left corner (logical (0, 0)).
  final Offset origin;

  /// Scale from logical canvas units to screen pixels at zoom 1.
  double get fitScale => _fitScale(canvasSize, size, inset);

  /// Scale from logical canvas units to screen pixels.
  double get scale => fitScale * zoom;

  /// The canvas on screen.
  Rect get canvasRect => Rect.fromLTWH(
    origin.dx,
    origin.dy,
    canvasSize.width * scale,
    canvasSize.height * scale,
  );

  Offset toLogical(Offset screen) =>
      scale == 0 ? Offset.zero : (screen - origin) / scale;

  Offset toScreen(Offset logical) => origin + logical * scale;

  Rect toScreenRect(Rect logical) =>
      Rect.fromPoints(toScreen(logical.topLeft), toScreen(logical.bottomRight));

  /// The part of the canvas that is visible, in logical units.
  Rect get visibleLogicalRect => Rect.fromPoints(
    toLogical(Offset.zero),
    toLogical(size.bottomRight(Offset.zero)),
  ).intersect(Offset.zero & canvasSize);

  /// The same zoom for a new view size; the logical point at the center of
  /// the view stays at the center.
  CanvasViewport resized(Size newSize) {
    if (newSize == size) return this;
    final center = toLogical(size.center(Offset.zero));
    final newScale = _fitScale(canvasSize, newSize, inset) * zoom;
    return CanvasViewport._(
      canvasSize,
      newSize,
      inset,
      zoom,
      newSize.center(Offset.zero) - center * newScale,
    );
  }

  /// Moved by [delta] screen pixels.
  CanvasViewport panned(Offset delta) =>
      CanvasViewport._(canvasSize, size, inset, zoom, origin + delta);

  /// Zoomed to [newZoom] (clamped) around [focal], a screen point that keeps
  /// the same logical point under it.
  CanvasViewport zoomedAt(double newZoom, Offset focal) {
    final logical = toLogical(focal);
    final z = newZoom.clamp(CanvasSpace.minZoom, CanvasSpace.maxZoom);
    return CanvasViewport._(
      canvasSize,
      size,
      inset,
      z,
      focal - logical * (fitScale * z),
    );
  }

  /// A two-finger gesture that started on [start] with its fingers
  /// [startSpan] apart around [startFocal], now [span] apart around
  /// [focal]: zooms by the change in span and keeps the logical point that
  /// was under the start focal point under the current one (so two fingers
  /// moving together pan).
  static CanvasViewport pinch({
    required CanvasViewport start,
    required Offset startFocal,
    required double startSpan,
    required Offset focal,
    required double span,
  }) {
    final ratio = startSpan <= 0 || span <= 0 ? 1.0 : span / startSpan;
    final z = (start.zoom * ratio).clamp(
      CanvasSpace.minZoom,
      CanvasSpace.maxZoom,
    );
    final logical = start.toLogical(startFocal);
    return CanvasViewport._(
      start.canvasSize,
      start.size,
      start.inset,
      z,
      focal - logical * (start.fitScale * z),
    );
  }

  static double _fitScale(Size canvas, Size size, double inset) {
    final w = math.max(0.0, size.width - 2 * inset);
    final h = math.max(0.0, size.height - 2 * inset);
    return math.min(w / canvas.width, h / canvas.height);
  }

  /// Per axis: centered while the canvas fits in the view (minus the
  /// insets), otherwise kept so it covers the view up to [inset].
  static Offset _clampOrigin(
    Size canvas,
    Size size,
    double inset,
    double zoom,
    Offset wanted,
  ) {
    final s = _fitScale(canvas, size, inset) * zoom;
    double axis(double value, double view, double extent) {
      if (extent <= view - 2 * inset + 0.001) return (view - extent) / 2;
      return value.clamp(view - inset - extent, inset);
    }

    return Offset(
      axis(wanted.dx, size.width, canvas.width * s),
      axis(wanted.dy, size.height, canvas.height * s),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CanvasViewport &&
      other.canvasSize == canvasSize &&
      other.size == size &&
      other.inset == inset &&
      other.zoom == zoom &&
      other.origin == origin;

  @override
  int get hashCode => Object.hash(canvasSize, size, inset, zoom, origin);

  @override
  String toString() =>
      'CanvasViewport(size: $size, zoom: $zoom, origin: $origin)';
}
