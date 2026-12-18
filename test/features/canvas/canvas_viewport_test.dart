import 'dart:ui';

import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _offsetCloseTo(Offset expected) => predicate<Offset>(
  (o) => (o - expected).distance < 1e-6,
  'close to $expected',
);

void main() {
  group('coordinate mapping', () {
    test('at zoom 1 the canvas fits and is centered', () {
      // A tall phone view: width limits.
      final tall = CanvasViewport(size: const Size(360, 600));
      expect(tall.fitScale, closeTo(360 / 1080, 1e-9));
      expect(tall.canvasRect.width, closeTo(360, 1e-9));
      expect(tall.canvasRect.height, closeTo(480, 1e-9));
      expect(tall.canvasRect.top, closeTo(60, 1e-9));

      // A wide view: height limits.
      final wide = CanvasViewport(size: const Size(800, 480));
      expect(wide.canvasRect.height, closeTo(480, 1e-9));
      expect(wide.canvasRect.width, closeTo(360, 1e-9));
      expect(wide.canvasRect.left, closeTo(220, 1e-9));
    });

    test('the inset keeps space around the paper', () {
      final viewport = CanvasViewport(size: const Size(384, 600), inset: 12);
      expect(viewport.canvasRect.left, closeTo(12, 1e-9));
      expect(viewport.canvasRect.width, closeTo(360, 1e-9));
    });

    test('screen and logical coordinates convert both ways', () {
      final viewport = CanvasViewport(
        size: const Size(360, 640),
        inset: 8,
      ).zoomedAt(2.5, const Offset(100, 300));
      for (final logical in const [
        Offset.zero,
        Offset(1080, 1440),
        Offset(540, 720),
        Offset(12.5, 1300.1),
      ]) {
        expect(
          viewport.toLogical(viewport.toScreen(logical)),
          _offsetCloseTo(logical),
        );
      }
    });

    test('canvas corners map to the paper corners', () {
      final viewport = CanvasViewport(size: const Size(360, 600));
      expect(
        viewport.toScreen(Offset.zero),
        _offsetCloseTo(viewport.canvasRect.topLeft),
      );
      expect(
        viewport.toScreen(const Offset(1080, 1440)),
        _offsetCloseTo(viewport.canvasRect.bottomRight),
      );
    });

    test(
      'every device maps a logical point to the same place on its paper',
      () {
        const logical = Offset(270, 1080);
        for (final size in const [
          Size(360, 640),
          Size(412, 915),
          Size(800, 1280),
          Size(1280, 800),
        ]) {
          final viewport = CanvasViewport(size: size);
          final screen = viewport.toScreen(logical);
          final paper = viewport.canvasRect;
          // A quarter across and three quarters down, on any screen.
          expect((screen.dx - paper.left) / paper.width, closeTo(0.25, 1e-9));
          expect((screen.dy - paper.top) / paper.height, closeTo(0.75, 1e-9));
        }
      },
    );
  });

  group('zoom and pan', () {
    final base = CanvasViewport(size: const Size(360, 600));

    test('zoom stays between 1x and 5x', () {
      expect(base.zoomedAt(0.2, const Offset(180, 300)).zoom, 1);
      expect(base.zoomedAt(12, const Offset(180, 300)).zoom, 5);
      expect(base.zoomedAt(3, const Offset(180, 300)).zoom, 3);
    });

    test('zooming keeps the point under the fingers in place', () {
      const focal = Offset(180, 300);
      final logical = base.toLogical(focal);
      final zoomed = base.zoomedAt(2, focal);
      expect(zoomed.toScreen(logical), _offsetCloseTo(focal));
    });

    test('the canvas cannot be dragged off screen', () {
      final zoomed = base.zoomedAt(3, const Offset(180, 300));
      for (final delta in const [
        Offset(5000, 0),
        Offset(-5000, 0),
        Offset(0, 5000),
        Offset(0, -5000),
      ]) {
        final rect = zoomed.panned(delta).canvasRect;
        expect(rect.left, lessThanOrEqualTo(1e-9));
        expect(rect.top, lessThanOrEqualTo(1e-9));
        expect(rect.right, greaterThanOrEqualTo(360 - 1e-9));
        expect(rect.bottom, greaterThanOrEqualTo(600 - 1e-9));
      }
    });

    test('at zoom 1 panning does nothing', () {
      expect(base.panned(const Offset(80, -40)).canvasRect, base.canvasRect);
    });

    test('an axis where the canvas still fits stays centered', () {
      // Zoom 1.1 on a tall view: wider than the view, shorter than it.
      final viewport = base
          .zoomedAt(1.1, const Offset(180, 300))
          .panned(const Offset(0, 50));
      expect(viewport.canvasRect.center.dy, closeTo(300, 1e-9));
    });

    test('pinch zooms by the change in finger distance', () {
      final pinched = CanvasViewport.pinch(
        start: base,
        startFocal: const Offset(180, 300),
        startSpan: 100,
        focal: const Offset(180, 300),
        span: 250,
      );
      expect(pinched.zoom, closeTo(2.5, 1e-9));
      expect(
        pinched.toScreen(base.toLogical(const Offset(180, 300))),
        _offsetCloseTo(const Offset(180, 300)),
      );
    });

    test('two fingers moving together pan', () {
      final zoomed = base.zoomedAt(2, const Offset(180, 300));
      final panned = CanvasViewport.pinch(
        start: zoomed,
        startFocal: const Offset(180, 300),
        startSpan: 120,
        focal: const Offset(150, 260),
        span: 120,
      );
      expect(panned.zoom, 2);
      expect(
        panned.canvasRect.topLeft - zoomed.canvasRect.topLeft,
        _offsetCloseTo(const Offset(-30, -40)),
      );
    });

    test('resizing keeps the zoom and the point at the center', () {
      final zoomed = base.zoomedAt(2, const Offset(100, 200));
      final center = zoomed.toLogical(const Offset(180, 300));
      final resized = zoomed.resized(const Size(360, 500));
      expect(resized.zoom, 2);
      expect(resized.toLogical(const Offset(180, 250)), _offsetCloseTo(center));
    });

    test('the visible part is the whole canvas at zoom 1', () {
      expect(base.visibleLogicalRect, CanvasSpace.bounds);
      final zoomed = base.zoomedAt(4, const Offset(180, 300));
      final visible = zoomed.visibleLogicalRect;
      expect(visible.width, closeTo(1080 / 4, 1e-6));
    });
  });
}
