import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../../voice/application/voice_controller.dart';
import '../application/board_live_session.dart';
import '../application/live_diagnostics.dart';

/// The hidden diagnostics of a room (long-press the room code), for testing
/// on real devices. Shows states and counts only: members are numbered in
/// the order of the members row (M1, M2…), never named; no message
/// contents, no keys or tokens.
Future<void> showLiveDiagnosticsSheet(
  BuildContext context, {
  required LiveDiagnostics diagnostics,
  required RoomLive? live,
  required VoiceController? voice,
  required List<String> memberIds,
  required String? userId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => LiveDiagnosticsSheet(
      diagnostics: diagnostics,
      live: live,
      voice: voice,
      memberIds: memberIds,
      userId: userId,
    ),
  );
}

class LiveDiagnosticsSheet extends StatelessWidget {
  const LiveDiagnosticsSheet({
    super.key,
    required this.diagnostics,
    required this.live,
    required this.voice,
    required this.memberIds,
    required this.userId,
  });

  final LiveDiagnostics diagnostics;
  final RoomLive? live;
  final VoiceController? voice;

  /// The members, in the order of the members row.
  final List<String> memberIds;
  final String? userId;

  @override
  Widget build(BuildContext context) {
    return _EverySecond(
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([diagnostics, live, voice]),
        builder: (context, _) => _build(context),
      ),
    );
  }

  Widget _build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final rows = diagnosticsRows(l10n);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.diagnosticsTitle,
                      style: textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: diagnosticsText(l10n)),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)
                        ?..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(content: Text(l10n.diagnosticsCopied)),
                        );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(l10n.diagnosticsCopy),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                l10n.diagnosticsNote,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  for (final (label, value) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          // Technical values read left to right.
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: SelectableText(
                              value,
                              style: textTheme.bodyMedium?.copyWith(
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What the sheet shows, as label and value.
  List<(String, String)> diagnosticsRows(AppLocalizations l10n) {
    final d = diagnostics;
    final none = l10n.diagnosticsNone;
    final live = this.live;
    final voice = this.voice;
    return [
      (
        l10n.diagnosticsChannel,
        [
          d.state.name,
          if (live != null) 'room: ${live.status.name}',
        ].join(' · '),
      ),
      (l10n.diagnosticsJoins, '${d.joins} / ${d.reopens}'),
      (
        l10n.diagnosticsReconnects,
        [
          '${math.max(0, d.joins - 1)}',
          for (final (:at, :reason) in d.rejoins.reversed)
            '${_ago(l10n, at)} · ${reason ?? '?'}',
        ].join('\n'),
      ),
      (
        l10n.diagnosticsLastError,
        switch ((d.lastError, d.lastErrorAt)) {
          (final error?, final at?) => '${_ago(l10n, at)} · $error',
          _ => none,
        },
      ),
      (l10n.diagnosticsSent, _counts(d.sent, none)),
      (l10n.diagnosticsReceived, _counts(d.received, none)),
      (
        l10n.diagnosticsRate,
        '${d.sentRate.perSecond.toStringAsFixed(1)} / '
            '${d.receivedRate.perSecond.toStringAsFixed(1)} '
            '(${d.sentRate.most} / ${d.receivedRate.most})',
      ),
      (l10n.diagnosticsRoomRate, '~${_roomRate(d).round()}'),
      (
        l10n.diagnosticsRepairs,
        '${d.gaps} / ${d.repairsAsked} / ${d.repairsAnswered}',
      ),
      (l10n.diagnosticsUnreadable, '${d.unreadable}'),
      (
        l10n.diagnosticsLastReceived,
        switch (d.lastReceivedAt) {
          final at? => _ago(l10n, at),
          null => none,
        },
      ),
      (
        l10n.diagnosticsPresent,
        [
          'channel ${_people(d.present)}',
          if (live != null) 'room ${_people(live.onlineUserIds)}',
        ].join('\n'),
      ),
      (
        l10n.diagnosticsVoice,
        voice == null
            ? none
            : [
                voice.status.name,
                if (voice.failure case final failure?) failure.name,
                'in voice ${voice.participants.length}',
                'mic ${voice.micOn ? 'on' : 'off'}',
              ].join(' · '),
      ),
      (
        l10n.diagnosticsVoiceDrops,
        voice == null
            ? none
            : '${voice.reconnects} / ${voice.lastDisconnect ?? none}',
      ),
    ];
  }

  /// Everything shown, as plain text to paste in a report.
  String diagnosticsText(AppLocalizations l10n) =>
      [for (final (label, value) in diagnosticsRows(l10n)) '$label: $value']
          .join('\n');

  /// Present user ids as numbers in the members row: "2: M1 (me), M3".
  String _people(Set<String> ids) {
    final labels = [
      for (final id in ids)
        switch (memberIds.indexOf(id)) {
          -1 => '?',
          final i => id == userId ? 'M${i + 1} (me)' : 'M${i + 1}',
        },
    ]..sort();
    return labels.isEmpty ? '0' : '${labels.length}: ${labels.join(', ')}';
  }

  /// Every message of the room is sent here or received here, and counts once
  /// for each device: for its sender, and for everyone it is delivered to.
  static double _roomRate(LiveDiagnostics d) =>
      (d.sentRate.perSecond + d.receivedRate.perSecond) *
      math.max(1, d.present.length);

  static String _counts(Map<String, int> counts, String none) {
    if (counts.isEmpty) return none;
    final entries = counts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return [for (final e in entries) '${e.key} ${e.value}'].join(' · ');
  }

  static String _ago(AppLocalizations l10n, DateTime at) {
    final seconds = clock.now().difference(at).inSeconds;
    final time = at.toLocal().toIso8601String().substring(11, 19);
    return '$time (${l10n.diagnosticsSecondsAgo(seconds < 0 ? 0 : seconds)})';
  }
}

/// Builds again every second: rates and times change by themselves.
class _EverySecond extends StatefulWidget {
  const _EverySecond({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_EverySecond> createState() => _EverySecondState();
}

class _EverySecondState extends State<_EverySecond> {
  late final Timer _timer = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
