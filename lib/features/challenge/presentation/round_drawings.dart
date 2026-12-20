import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../boards/presentation/board_messages.dart';
import '../../boards/presentation/widgets/member_avatar.dart';
import '../../canvas/domain/canvas_space.dart';
import '../../canvas/domain/stroke.dart';
import '../../canvas/rendering/stroke_geometry.dart';
import '../../community/domain/post.dart' show WorkRef;
import '../../community/presentation/widgets/publish_work_button.dart';
import '../../scrapbook/application/scrapbook_providers.dart';
import '../../scrapbook/rendering/scrapbook_export.dart';
import '../application/challenge_session.dart';
import '../domain/challenge.dart';
import 'challenge_widgets.dart';
import 'picking_view.dart';

/// The drawings of a revealed round: one for a team, side by side in versus
/// mode, with their badges. [onGiveBadge] opens the badges for a drawing;
/// null when none can be given.
class RoundDrawings extends StatelessWidget {
  const RoundDrawings({
    super.key,
    required this.session,
    required this.round,
    this.onGiveBadge,
  });

  final ChallengeSession session;
  final ChallengeRound round;
  final void Function(ChallengeDrawing drawing)? onGiveBadge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final art = session.artOf(round.id);

    if (art?.failure case final failure?) {
      return Column(
        children: [
          Text(l10n.challengeArtError, style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            l10n.boardFailureMessage(failure),
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => session.loadArt(round),
            child: Text(l10n.retry),
          ),
        ],
      );
    }
    if (art == null || !art.ready) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final prompt = round.prompt;
    final idea = prompt == null ? '' : l10n.ideaText(prompt);
    final empty = round.isVersus
        ? round.drawings.isEmpty
        : art.strokesOf(null).isEmpty;
    if (empty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          l10n.challengeNoDrawings,
          textAlign: TextAlign.center,
          style: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
        ),
      );
    }
    if (!round.isVersus) {
      return DrawingCard(
        strokes: art.strokesOf(null),
        title: l10n.challengeTeamDrawing,
        idea: idea,
        children: [
          const SizedBox(height: 8),
          PublishWorkButton(work: WorkRef.round(session.boardId, round.id)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final columns = constraints.maxWidth >= 600 ? 4 : 2;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final drawing in round.drawings)
              SizedBox(
                width: width,
                child: _VersusDrawing(
                  session: session,
                  roundId: round.id,
                  drawing: drawing,
                  strokes: art.strokesOf(drawing.id),
                  idea: idea,
                  onGiveBadge:
                      onGiveBadge == null || drawing.authorId == session.userId
                      ? null
                      : () => onGiveBadge!(drawing),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VersusDrawing extends StatelessWidget {
  const _VersusDrawing({
    required this.session,
    required this.roundId,
    required this.drawing,
    required this.strokes,
    required this.idea,
    required this.onGiveBadge,
  });

  final ChallengeSession session;
  final String roundId;
  final ChallengeDrawing drawing;
  final List<Stroke> strokes;
  final String idea;
  final VoidCallback? onGiveBadge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final member = session.memberOf(drawing.authorId);
    final name = l10n.nameOf(member);
    final mine = drawing.authorId == session.userId;
    return DrawingCard(
      strokes: strokes,
      title: mine ? l10n.challengeYourDrawing : l10n.challengeDrawingOf(name),
      idea: idea,
      avatar: member == null
          ? null
          : ExcludeSemantics(child: MemberAvatar(member: member, size: 28)),
      caption: mine ? l10n.challengeYourDrawing : name,
      children: [
        if (drawing.badges.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final badge in ChallengeBadge.values)
                if (drawing.count(badge) case final count when count > 0)
                  BadgeChip(badge: badge, count: count),
            ],
          ),
        ],
        // Everyone publishes their own drawing only.
        if (mine) ...[
          const SizedBox(height: 8),
          PublishWorkButton(
            work: WorkRef.round(
              session.boardId,
              roundId,
              drawingId: drawing.id,
            ),
          ),
        ],
        if (onGiveBadge != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onGiveBadge,
            child: Text(
              l10n.challengeGiveBadge,
              textAlign: TextAlign.center,
              semanticsLabel: l10n.challengeGiveBadgeTitle(name),
            ),
          ),
        ],
      ],
    );
  }
}

/// A badge a drawing got, with how many gave it.
class BadgeChip extends StatelessWidget {
  const BadgeChip({super.key, required this.badge, required this.count});

  final ChallengeBadge badge;
  final int count;

  @override
  Widget build(BuildContext context) {
    final name = AppLocalizations.of(context).badgeName(badge);
    return Semantics(
      label: count == 1 ? name : '$name, $count',
      excludeSemantics: true,
      child: Tooltip(
        message: name,
        triggerMode: TooltipTriggerMode.tap,
        child: PillLabel(
          text: count == 1 ? badge.emoji : '${badge.emoji} $count',
          backgroundColor: AppColors.mustard,
        ),
      ),
    );
  }
}

/// A finished drawing on its paper, with a button to share it. Tapping it
/// shows it on the whole screen.
class DrawingCard extends StatelessWidget {
  const DrawingCard({
    super.key,
    required this.strokes,
    required this.title,
    required this.idea,
    this.avatar,
    this.caption,
    this.children = const [],
  });

  final List<Stroke> strokes;

  /// What screen readers call the drawing.
  final String title;
  final String idea;
  final Widget? avatar;

  /// Shown under the drawing; [title] by default.
  final String? caption;
  final List<Widget> children;

  void _open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) =>
              DrawingViewer(strokes: strokes, title: title, idea: idea),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.smAll,
        side: BorderSide(color: AppColors.outline, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            image: true,
            label: title,
            child: InkWell(
              onTap: () => _open(context),
              child: PaperDrawing(strokes: strokes),
            ),
          ),
          const Divider(height: 1, color: AppColors.outline),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 2, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (avatar case final avatar?) ...[
                      avatar,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        caption ?? title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall,
                      ),
                    ),
                    ShareDrawingButton(strokes: strokes, idea: idea),
                  ],
                ),
                if (children.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shares one drawing as a picture.
class ShareDrawingButton extends ConsumerStatefulWidget {
  const ShareDrawingButton({
    super.key,
    required this.strokes,
    required this.idea,
  });

  final List<Stroke> strokes;

  /// Subject of what is shared.
  final String idea;

  @override
  ConsumerState<ShareDrawingButton> createState() => _ShareDrawingButtonState();
}

class _ShareDrawingButtonState extends ConsumerState<ShareDrawingButton> {
  bool _busy = false;

  Future<void> _share() async {
    final share = ref.read(shareImageProvider);
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).shareAsImageFailed;
    setState(() => _busy = true);
    try {
      final Uint8List png = await renderScrapbookPng(
        strokes: widget.strokes,
        items: const [],
        loadImage: (_, _) async => null,
      );
      await share(png, subject: widget.idea);
    } on Object {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context).shareAsImage,
    onPressed: _busy ? null : _share,
    icon: _busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : const Icon(Icons.ios_share_rounded, size: 22),
  );
}

/// One drawing on the whole screen, to zoom into.
class DrawingViewer extends StatelessWidget {
  const DrawingViewer({
    super.key,
    required this.strokes,
    required this.title,
    required this.idea,
  });

  final List<Stroke> strokes;
  final String title;
  final String idea;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.closeScreen,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(title, overflow: TextOverflow.ellipsis),
        actions: [
          ShareDrawingButton(strokes: strokes, idea: idea),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: CanvasSpace.maxZoom,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Semantics(
                      image: true,
                      label: title,
                      child: PaperDrawing(strokes: strokes),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Text(
                idea,
                textDirection: ideaDirection(idea),
                textAlign: TextAlign.center,
                style: textTheme.titleMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Finished strokes on white paper, as large as there is room.
class PaperDrawing extends StatefulWidget {
  const PaperDrawing({super.key, required this.strokes});

  final List<Stroke> strokes;

  @override
  State<PaperDrawing> createState() => _PaperDrawingState();
}

class _PaperDrawingState extends State<PaperDrawing> {
  late ui.Picture _picture = _record();

  ui.Picture _record() {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..clipRect(CanvasSpace.bounds)
      ..drawRect(CanvasSpace.bounds, ui.Paint()..color = AppColors.white)
      // Its own layer, so the eraser clears ink and not the paper.
      ..saveLayer(CanvasSpace.bounds, ui.Paint());
    for (final stroke in widget.strokes) {
      canvas.drawPath(
        strokePath(stroke),
        strokePaint(stroke.tool, stroke.color),
      );
    }
    canvas.restore();
    return recorder.endRecording();
  }

  @override
  void didUpdateWidget(PaperDrawing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.strokes, widget.strokes)) return;
    final old = _picture;
    _picture = _record();
    // The last frame may still use it.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: CanvasSpace.width / CanvasSpace.height,
    child: RepaintBoundary(
      child: CustomPaint(painter: _PicturePainter(_picture)),
    ),
  );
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

/// Chooses a badge for [drawing]. Each can be given once in a round.
Future<void> showBadgeSheet(
  BuildContext context, {
  required ChallengeSession session,
  required ChallengeDrawing drawing,
  required RunChallengeAction run,
}) async {
  final badge = await showChallengeSheet<ChallengeBadge>(
    context,
    builder: (context) => ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final textTheme = Theme.of(context).textTheme;
        final name = l10n.nameOf(session.memberOf(drawing.authorId));
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.challengeGiveBadgeTitle(name),
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.challengeBadgesHint,
              style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
            const SizedBox(height: 8),
            for (final badge in ChallengeBadge.values)
              _BadgeTile(
                badge: badge,
                given: session.round?.badgeFrom(session.userId, badge)?.id,
                drawingId: drawing.id,
                onTap: () => Navigator.of(context).pop(badge),
              ),
          ],
        );
      },
    ),
  );
  if (badge != null) await run(session.giveBadge(drawing.id, badge));
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({
    required this.badge,
    required this.given,
    required this.drawingId,
    required this.onTap,
  });

  final ChallengeBadge badge;

  /// The drawing this user gave it to.
  final String? given;
  final String drawingId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: given == null,
      leading: ExcludeSemantics(
        child: Text(badge.emoji, style: const TextStyle(fontSize: 28)),
      ),
      title: Text(l10n.badgeName(badge)),
      subtitle: given == null
          ? null
          : Text(
              given == drawingId
                  ? l10n.challengeBadgeHere
                  : l10n.challengeBadgeElsewhere,
            ),
      trailing: given == drawingId
          ? const Icon(Icons.check_circle_rounded, color: AppColors.teal)
          : null,
      onTap: onTap,
    );
  }
}
