import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/domain/board.dart';
import '../../canvas/application/canvas_controller.dart';
import '../../canvas/domain/canvas_space.dart';
import '../../canvas/rendering/canvas_cover.dart';
import '../application/item_images.dart';
import '../application/scrapbook_session.dart';
import '../domain/board_item.dart';
import '../domain/item_gestures.dart';
import '../rendering/item_painting.dart';

/// The images and notes over the drawing. In the arrange mode fingers move
/// them (see [ItemGestureTracker]); otherwise touches go to the drawing below.
class ItemsLayer extends StatefulWidget {
  const ItemsLayer({
    super.key,
    required this.session,
    required this.images,
    required this.controller,
    required this.members,
  });

  final ScrapbookSession session;
  final ItemImages images;
  final CanvasController controller;
  final List<BoardMember> members;

  @override
  State<ItemsLayer> createState() => _ItemsLayerState();
}

class _ItemsLayerState extends State<ItemsLayer> implements ItemGestureTarget {
  final ItemPainting _painting = ItemPainting();
  final GlobalKey _paintKey = GlobalKey();

  /// Everything that moves items on the screen.
  late Listenable _movement;
  late final ItemGestureTracker _tracker = ItemGestureTracker(this);

  ScrapbookSession get _session => widget.session;
  CanvasController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _session.addListener(_forgetImages);
    _movement = Listenable.merge([
      _session,
      _session.paintSignal,
      _controller.paintSignal,
    ])..addListener(_updateSemantics);
  }

  /// Repainting alone would leave screen readers with the old places.
  void _updateSemantics() =>
      _paintKey.currentContext?.findRenderObject()?.markNeedsSemanticsUpdate();

  @override
  void didUpdateWidget(ItemsLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.controller != widget.controller) {
      oldWidget.session.removeListener(_forgetImages);
      _movement.removeListener(_updateSemantics);
      _listen();
    }
  }

  @override
  void dispose() {
    _session.removeListener(_forgetImages);
    _movement.removeListener(_updateSemantics);
    _painting.clear();
    super.dispose();
  }

  void _forgetImages() => widget.images.retain({
    for (final item in _session.items)
      if (item.content case ImageContent(:final path)) path,
  });

  // --- ItemGestureTarget -----------------------------------------------------

  @override
  Offset toLogical(Offset position) => _controller.viewport.toLogical(position);

  @override
  String? itemAt(Offset position) {
    final point = toLogical(position);
    final scale = _controller.viewport.scale;
    if (scale == 0) return null;
    // The selected item wins where items overlap, and small ones are easier
    // to hit than they look.
    final selected = _session.selected;
    final ordered = [?selected, ..._session.items.reversed];
    for (final item in ordered) {
      if (_painting.hits(
        item.content,
        _session.transformOf(item),
        point,
        slop: (item.id == selected?.id ? 14 : 4) / scale,
      )) {
        return item.id;
      }
    }
    return null;
  }

  @override
  ItemTransform? grab(String id) {
    if (_session.grab(id)) return _session.itemOf(id)?.transform;
    _showHolder(id);
    return null;
  }

  /// Someone else is moving the item: says who.
  void _showHolder(String id) {
    final holder = _session.lockedBy(id);
    final name = widget.members
        .where((m) => m.userId == holder)
        .firstOrNull
        ?.displayName;
    if (name == null) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).itemHeldBy(name))),
      );
  }

  @override
  void moveItem(ItemTransform transform) => _session.moveTo(transform);

  @override
  void releaseItem() => _session.release();

  @override
  void cancelItem() => _session.cancelDrag();

  @override
  void tap(String? id) => _session.select(id);

  @override
  void viewStart(Offset focal, double span) =>
      _controller.transformStart(focal, span);

  @override
  void viewUpdate(Offset focal, double span) =>
      _controller.transformUpdate(focal, span);

  @override
  void viewEnd() => _controller.transformEnd();

  // ---------------------------------------------------------------------------

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final factor = event.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1;
      _controller.zoomBy(factor, event.localPosition);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _session,
      builder: (context, child) => IgnorePointer(
        ignoring: _session.mode != ScrapbookMode.arrange,
        child: child,
      ),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) =>
            _tracker.pointerDown(event.pointer, event.localPosition),
        onPointerMove: (event) =>
            _tracker.pointerMove(event.pointer, event.localPosition),
        onPointerUp: (event) => _tracker.pointerUp(event.pointer),
        onPointerCancel: (event) => _tracker.pointerCancel(event.pointer),
        onPointerSignal: _onPointerSignal,
        child: RepaintBoundary(
          child: CustomPaint(
            key: _paintKey,
            size: Size.infinite,
            painter: ItemsPainter(
              session: _session,
              images: widget.images,
              controller: _controller,
              painting: _painting,
              members: widget.members,
              l10n: l10n,
              labelStyle: Theme.of(context).textTheme.labelSmall!
                  .copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the items of [session] as they are on the screen.
void _paintItems(
  Canvas canvas,
  CanvasViewport viewport, {
  required ScrapbookSession session,
  required ItemImages images,
  required ItemPainting painting,
}) {
  canvas
    ..save()
    ..clipRect(Offset.zero & viewport.size)
    ..clipRect(viewport.canvasRect)
    ..translate(viewport.canvasRect.left, viewport.canvasRect.top)
    ..scale(viewport.scale);
  for (final item in session.items) {
    final pending = session.pendingOf(item.id);
    painting.paint(
      canvas,
      item.content,
      session.transformOf(item),
      image: switch (item.content) {
        ImageContent(:final path) => images.imageFor(path),
        NoteContent() => null,
      },
      opacity: pending == null ? 1 : 0.6,
    );
  }
  canvas.restore();
}

/// The items over the drawing, without who holds them and the like.
class ItemsCover implements CanvasCover {
  const ItemsCover(this.session, this.images);

  final ScrapbookSession session;
  final ItemImages images;

  @override
  Listenable get changes =>
      Listenable.merge([session, session.paintSignal, images]);

  @override
  void paint(Canvas canvas, CanvasViewport viewport) {
    if (viewport.size.isEmpty || viewport.scale == 0) return;
    final painting = ItemPainting();
    _paintItems(
      canvas,
      viewport,
      session: session,
      images: images,
      painting: painting,
    );
    painting.clear();
  }

  @override
  bool operator ==(Object other) =>
      other is ItemsCover && other.session == session && other.images == images;

  @override
  int get hashCode => Object.hash(session, images);
}

/// Paints the items, and over them who holds what, the selection, and how far
/// uploads are.
class ItemsPainter extends CustomPainter {
  ItemsPainter({
    required this.session,
    required this.images,
    required this.controller,
    required this.painting,
    required this.members,
    required this.l10n,
    required this.labelStyle,
  }) : super(
         repaint: Listenable.merge([
           session,
           session.paintSignal,
           images,
           controller.paintSignal,
         ]),
       );

  final ScrapbookSession session;
  final ItemImages images;
  final CanvasController controller;
  final ItemPainting painting;
  final List<BoardMember> members;
  final AppLocalizations l10n;
  final TextStyle labelStyle;

  BoardMember? _member(String? userId) =>
      members.where((m) => m.userId == userId).firstOrNull;

  @override
  void paint(Canvas canvas, Size size) {
    final viewport = controller.viewport;
    if (viewport.size.isEmpty || viewport.scale == 0) return;
    final items = session.items;
    if (items.isEmpty) return;

    _paintItems(
      canvas,
      viewport,
      session: session,
      images: images,
      painting: painting,
    );

    // Outlines and badges keep their size on screen at every zoom.
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (final item in items) {
      _paintState(canvas, item);
    }
    canvas.restore();
  }

  void _paintState(Canvas canvas, BoardItem item) {
    final viewport = controller.viewport;
    final transform = session.transformOf(item);
    final center = viewport.toScreen(transform.center);
    final pending = session.pendingOf(item.id);

    if (pending != null) {
      pending.failed
          ? _paintBadge(canvas, center, Icons.priority_high_rounded, true)
          : _paintProgress(
              canvas,
              center,
              item.isImage ? pending.progress : null,
            );
    } else if (item.content case ImageContent(:final path)) {
      switch (images.stateOf(path)) {
        case ItemImageState.loading:
          _paintBadge(canvas, center, Icons.image_outlined, false);
        case ItemImageState.failed:
          _paintBadge(canvas, center, Icons.cloud_off_rounded, false);
        case ItemImageState.missing:
          _paintBadge(canvas, center, Icons.broken_image_outlined, false);
        case ItemImageState.ready:
          break;
      }
    }

    final holder = _member(session.lockedBy(item.id));
    final selected = session.selected?.id == item.id;
    if (holder == null && !selected) return;
    final corners = [
      for (final corner in painting.cornersOf(
        item.content,
        transform,
        outset: 4 / viewport.scale,
      ))
        viewport.toScreen(corner),
    ];
    canvas.drawPath(
      Path()..addPolygon(corners, true),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = holder?.avatarColor ?? AppColors.pink,
    );
    if (holder != null) {
      _paintName(canvas, corners, holder);
      return;
    }
    for (final corner in corners) {
      canvas
        ..drawCircle(corner, 5.5, Paint()..color = AppColors.white)
        ..drawCircle(
          corner,
          5.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = AppColors.pink,
        );
    }
  }

  void _paintBadge(Canvas canvas, Offset center, IconData icon, bool error) {
    final text = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 22,
          color: error ? AppColors.white : AppColors.mutedText,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.drawCircle(
      center,
      18,
      Paint()
        ..color = error
            ? AppColors.error
            : AppColors.white.withValues(alpha: 0.85),
    );
    text
      ..paint(canvas, center - Offset(text.width / 2, text.height / 2))
      ..dispose();
  }

  void _paintProgress(Canvas canvas, Offset center, double? progress) {
    canvas.drawCircle(
      center,
      20,
      Paint()..color = AppColors.white.withValues(alpha: 0.9),
    );
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawCircle(center, 13, arc..color = AppColors.outline)
      ..drawArc(
        Rect.fromCircle(center: center, radius: 13),
        -math.pi / 2,
        2 * math.pi * math.max(progress ?? 0.25, 0.04),
        false,
        arc..color = AppColors.pink,
      );
  }

  void _paintName(Canvas canvas, List<Offset> corners, BoardMember member) {
    final top = corners.reduce((a, b) => a.dy <= b.dy ? a : b);
    final text = TextPainter(
      text: TextSpan(text: member.displayName, style: labelStyle),
      textDirection: noteDirection(member.displayName),
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 120);
    final rect = Rect.fromCenter(
      center: Offset(
        corners.map((c) => c.dx).reduce((a, b) => a + b) / 4,
        math.max(top.dy - 14, 14),
      ),
      width: text.width + 16,
      height: text.height + 6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(20)),
      Paint()..color = member.avatarColor,
    );
    text
      ..paint(canvas, rect.center - Offset(text.width / 2, text.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(ItemsPainter oldDelegate) =>
      oldDelegate.session != session ||
      oldDelegate.images != images ||
      oldDelegate.controller != controller ||
      oldDelegate.members != members ||
      oldDelegate.l10n != l10n;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final viewport = controller.viewport;
    if (viewport.size.isEmpty) return const [];
    final arranging = session.mode == ScrapbookMode.arrange;
    return [
      for (final item in session.items)
        CustomPainterSemantics(
          key: ValueKey(item.id),
          rect: _screenBounds(item).intersect(Offset.zero & size),
          properties: SemanticsProperties(
            label: labelOf(item),
            textDirection: l10n.localeName.startsWith('ar')
                ? TextDirection.rtl
                : TextDirection.ltr,
            image: item.isImage,
            selected: arranging ? session.selected?.id == item.id : null,
            onTap: arranging ? () => session.select(item.id) : null,
          ),
        ),
    ].where((s) => !s.rect.isEmpty).toList();
  };

  Rect _screenBounds(BoardItem item) {
    final corners = painting
        .cornersOf(item.content, session.transformOf(item))
        .map(controller.viewport.toScreen);
    return corners.fold(
      Rect.fromPoints(corners.first, corners.first),
      (bounds, c) => bounds.expandToInclude(Rect.fromPoints(c, c)),
    );
  }

  /// "Photo by Layla", "Note: best day ever".
  String labelOf(BoardItem item) => switch (item.content) {
    ImageContent() => switch (_member(item.authorId)) {
      final author? => l10n.itemPhotoBy(author.displayName),
      null => l10n.itemPhoto,
    },
    NoteContent(:final text) => l10n.itemNote(text),
  };

  @override
  bool shouldRebuildSemantics(ItemsPainter oldDelegate) => true;
}
