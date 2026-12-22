import 'dart:math' as math;
import 'dart:ui' as ui;

import '../domain/canvas_space.dart';
import '../domain/drawing_document.dart';
import '../domain/stroke.dart';
import 'stroke_geometry.dart';

/// Longest side of a cached image, in pixels; well inside every GPU's
/// texture limit.
const int _maxImageSide = 4096;

/// Cached rasters of the finished strokes (the ink layer), so a frame only
/// draws an image or two plus the stroke under the finger, however many
/// strokes the board has.
///
/// - All committed strokes are recorded once into a picture in logical
///   units. Saving more strokes adds them on top; loading rebuilds it.
/// - The **base** view rasterizes the whole canvas at the size it has on
///   screen at zoom 1. Its committed image is redrawn only when the
///   committed strokes or the screen size change; its ink image (committed
///   image plus pending strokes: unsaved ones and other members' live
///   ones) when the pending strokes change.
/// - When zoomed in, a **detail** view rasterizes just the visible part at
///   full screen resolution, once the gesture is over, so strokes stay
///   sharp at 5x. While fingers move, the existing images are scaled.
///
/// Images are transparent where there is no ink, and the eraser clears to
/// transparent, so the paper shows through.
class InkCache {
  ui.Picture? _committedPicture;
  int _pictureEpoch = -1;
  int _pictureCount = 0;
  int _pictureVersion = 0;

  /// Outlines of pending strokes (they are redrawn into the ink image on
  /// every change). Committed strokes live in the picture instead.
  final Map<String, ui.Path> _paths = {};

  final _InkView _base = _InkView();
  final _InkView _detail = _InkView();

  /// Number of times a committed image was rasterized; for tests.
  int get committedRasterCount =>
      _base.committedRasters + _detail.committedRasters;

  ui.Path pathFor(Stroke stroke) =>
      _paths[stroke.id] ?? (_paths[stroke.id] = strokePath(stroke));

  /// Outlines of other members' strokes in progress, by id, with the
  /// point count they were made for.
  final Map<String, (int, ui.Path)> _livePaths = {};

  /// The outline of a stroke still being drawn by another member, reused
  /// until it gets more points.
  ui.Path liveOutline(
    String id,
    List<double> points,
    double width, {
    String? brush,
  }) {
    final cached = _livePaths[id];
    if (cached != null && cached.$1 == points.length) return cached.$2;
    final path = inkPath(points, width, brush: brush, complete: false);
    _livePaths[id] = (points.length, path);
    return path;
  }

  /// Forgets live outlines of strokes that are no longer in progress.
  void retainLive(Iterable<String> ids) {
    if (_livePaths.isEmpty) return;
    final keep = ids.toSet();
    _livePaths.removeWhere((id, _) => !keep.contains(id));
  }

  /// Brings the images up to date with [document] for [viewport]. Set
  /// [allowDetail] to false while the view is moving.
  void sync(
    DrawingDocument document,
    CanvasViewport viewport,
    double devicePixelRatio, {
    required bool allowDetail,
  }) {
    _syncPicture(document);

    final baseScale = viewport.fitScale * devicePixelRatio;
    _base.sync(
      region: ui.Offset.zero & viewport.canvasSize,
      pixelScale: baseScale,
      picture: _committedPicture,
      pictureVersion: _pictureVersion,
      document: document,
      pathFor: pathFor,
    );

    if (viewport.zoom <= 1.05) {
      _detail.clear();
    } else if (allowDetail) {
      final region = viewport.visibleLogicalRect;
      if (region.isEmpty) {
        _detail.clear();
      } else {
        _detail.sync(
          region: region,
          pixelScale: viewport.scale * devicePixelRatio,
          picture: _committedPicture,
          pictureVersion: _pictureVersion,
          document: document,
          pathFor: pathFor,
        );
      }
    }

    // Saved strokes moved into the picture: forget their outlines.
    if (_paths.length > document.pendingCount) {
      final ids = {for (final s in document.pending) s.id};
      _paths.removeWhere((id, _) => !ids.contains(id));
    }
  }

  /// Draws the ink (inside a layer the caller opened) for [viewport].
  void paint(ui.Canvas canvas, CanvasViewport viewport) {
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
    _base.paint(canvas, viewport, paint);
    if (_detail.ink != null) {
      // Replace the blurrier base pixels under the detail image.
      canvas.drawRect(
        viewport.toScreenRect(_detail.region),
        ui.Paint()..blendMode = ui.BlendMode.clear,
      );
      _detail.paint(canvas, viewport, paint);
    }
  }

  void _syncPicture(DrawingDocument document) {
    final committed = document.committed;
    if (_committedPicture != null &&
        _pictureEpoch == document.committedEpoch &&
        _pictureCount == committed.length) {
      return;
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final appendOnly =
        _committedPicture != null &&
        _pictureEpoch == document.committedEpoch &&
        _pictureCount < committed.length;
    if (appendOnly) {
      canvas.drawPicture(_committedPicture!);
      for (final stroke in committed.skip(_pictureCount)) {
        _drawStroke(canvas, stroke, pathFor(stroke));
      }
    } else {
      for (final stroke in committed) {
        // Not cached: thousands of outlines would sit in memory for no use.
        _drawStroke(canvas, stroke, _paths[stroke.id] ?? strokePath(stroke));
      }
    }
    _committedPicture?.dispose();
    _committedPicture = recorder.endRecording();
    _pictureEpoch = document.committedEpoch;
    _pictureCount = committed.length;
    _pictureVersion++;
  }

  void dispose() {
    _base.clear();
    _detail.clear();
    _committedPicture?.dispose();
    _committedPicture = null;
    _paths.clear();
    _livePaths.clear();
  }
}

void _drawStroke(ui.Canvas canvas, Stroke stroke, ui.Path path) =>
    canvas.drawPath(path, strokePaint(stroke.tool, stroke.color));

ui.Image _rasterize(ui.PictureRecorder recorder, int width, int height) {
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(width, height);
  } finally {
    picture.dispose();
  }
}

/// The ink rasterized for one logical [region] at [pixelScale] pixels per
/// logical unit.
class _InkView {
  ui.Rect region = ui.Rect.zero;
  double pixelScale = 0;

  ui.Image? committed;
  int _committedPictureVersion = -1;

  ui.Image? ink;
  int _inkPendingRevision = -1;
  ui.Image? _inkCommittedImage;

  int committedRasters = 0;

  void sync({
    required ui.Rect region,
    required double pixelScale,
    required ui.Picture? picture,
    required int pictureVersion,
    required DrawingDocument document,
    required ui.Path Function(Stroke) pathFor,
  }) {
    // Keep images within the size limit by lowering the resolution.
    final longest = math.max(region.width, region.height) * pixelScale;
    final scale = longest > _maxImageSide
        ? pixelScale * _maxImageSide / longest
        : pixelScale;
    final width = (region.width * scale).ceil();
    final height = (region.height * scale).ceil();
    if (width <= 0 || height <= 0 || picture == null) {
      clear();
      return;
    }

    final viewChanged = region != this.region || scale != this.pixelScale;
    if (viewChanged ||
        committed == null ||
        _committedPictureVersion != pictureVersion) {
      this.region = region;
      this.pixelScale = scale;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..scale(scale)
        ..translate(-region.left, -region.top)
        ..drawPicture(picture);
      final image = _rasterize(recorder, width, height);
      committed?.dispose();
      committed = image;
      _committedPictureVersion = pictureVersion;
      committedRasters++;
    }

    if (ink == null ||
        _inkCommittedImage != committed ||
        _inkPendingRevision != document.pendingRevision) {
      final pending = document.pending;
      ui.Image image;
      if (pending.isEmpty) {
        // Share the committed image; nothing to add.
        image = committed!.clone();
      } else {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..drawImage(committed!, ui.Offset.zero, ui.Paint())
          ..scale(scale)
          ..translate(-region.left, -region.top);
        for (final stroke in pending) {
          _drawStroke(canvas, stroke, pathFor(stroke));
        }
        image = _rasterize(recorder, width, height);
      }
      ink?.dispose();
      ink = image;
      _inkCommittedImage = committed;
      _inkPendingRevision = document.pendingRevision;
    }
  }

  void paint(ui.Canvas canvas, CanvasViewport viewport, ui.Paint paint) {
    final image = ink;
    if (image == null) return;
    final src = ui.Rect.fromLTWH(
      0,
      0,
      region.width * pixelScale,
      region.height * pixelScale,
    );
    canvas.drawImageRect(image, src, viewport.toScreenRect(region), paint);
  }

  void clear() {
    committed?.dispose();
    committed = null;
    ink?.dispose();
    ink = null;
    _inkCommittedImage = null;
    _committedPictureVersion = -1;
    _inkPendingRevision = -1;
    region = ui.Rect.zero;
    pixelScale = 0;
  }
}
