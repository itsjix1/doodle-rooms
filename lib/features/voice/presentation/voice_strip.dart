import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../../live/presentation/live_widgets.dart';
import '../application/voice_controller.dart';
import 'voice_actions.dart';

/// Voice controls at the end of the room's members row: a join button, or
/// the microphone, speaker, leave and panel buttons. Fewer buttons show
/// when the row is full; the panel has them all.
class VoiceStrip extends StatelessWidget {
  const VoiceStrip({super.key, required this.voice, required this.onOpenPanel});

  final VoiceController voice;
  final VoidCallback onOpenPanel;

  static const double buttonSize = 40;
  static const double gap = 4;

  /// Width of [count] buttons in a row.
  static double widthFor(int count) => count * buttonSize + (count - 1) * gap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) =>
            _build(context, constraints.maxWidth),
      ),
    );
  }

  Widget _build(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context);
    switch (voice.status) {
      case VoiceStatus.idle ||
          VoiceStatus.failed ||
          VoiceStatus.droppedInBackground:
        final label = voice.status == VoiceStatus.droppedInBackground
            ? l10n.voiceRejoin
            : l10n.voiceJoin;
        return _JoinButton(
          label: label,
          compact: width < 150,
          onPressed: voice.join,
        );
      case VoiceStatus.connecting:
        return Semantics(
          liveRegion: true,
          label: l10n.voiceJoining,
          child: const SizedBox.square(
            dimension: buttonSize,
            child: Padding(
              padding: EdgeInsets.all(11),
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        );
      case VoiceStatus.connected || VoiceStatus.reconnecting:
        final showDeafen = width >= widthFor(3);
        final showLeave = width >= widthFor(4);
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [
            MicButton(voice: voice),
            if (showDeafen) DeafenButton(voice: voice),
            if (showLeave) LeaveVoiceButton(voice: voice),
            _PanelButton(
              count: voice.participants.length,
              onPressed: onOpenPanel,
            ),
          ],
        );
    }
  }
}

ButtonStyle _roundStyle({
  required Color background,
  required Color foreground,
}) => IconButton.styleFrom(
  backgroundColor: background,
  foregroundColor: foreground,
  fixedSize: const Size.square(VoiceStrip.buttonSize),
  minimumSize: const Size.square(VoiceStrip.buttonSize),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  iconSize: 20,
);

/// Microphone on or off. Off by default; the first time on asks for the
/// permission.
class MicButton extends StatelessWidget {
  const MicButton({super.key, required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = voice.micOn;
    return IconButton(
      tooltip: on ? l10n.voiceMicTurnOff : l10n.voiceMicTurnOn,
      isSelected: on,
      onPressed: () => toggleMicrophone(context, voice),
      style: on
          ? _roundStyle(background: AppColors.teal, foreground: AppColors.white)
          : _roundStyle(background: AppColors.white, foreground: AppColors.ink),
      icon: Icon(on ? Icons.mic_rounded : Icons.mic_off_rounded),
    );
  }
}

/// Speaker on or off: off mutes every incoming voice on this device.
class DeafenButton extends StatelessWidget {
  const DeafenButton({super.key, required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final deafened = voice.deafened;
    return IconButton(
      tooltip: deafened ? l10n.voiceUndeafen : l10n.voiceDeafen,
      isSelected: deafened,
      onPressed: voice.toggleDeafen,
      style: deafened
          ? _roundStyle(background: AppColors.ink, foreground: AppColors.white)
          : _roundStyle(background: AppColors.white, foreground: AppColors.ink),
      icon: Icon(deafened ? Icons.headset_off_rounded : Icons.headset_rounded),
    );
  }
}

class LeaveVoiceButton extends StatelessWidget {
  const LeaveVoiceButton({super.key, required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: AppLocalizations.of(context).voiceLeave,
      onPressed: voice.leave,
      style: _roundStyle(
        background: const Color(0xFFFBE3E1),
        foreground: AppColors.error,
      ),
      icon: const Icon(Icons.call_end_rounded),
    );
  }
}

class _PanelButton extends StatelessWidget {
  const _PanelButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The count sits on the button's corner, clear of the icon.
    return Badge(
      label: Text('$count'),
      backgroundColor: AppColors.ink,
      textColor: AppColors.white,
      offset: const Offset(-2, -2),
      child: IconButton(
        tooltip: l10n.voiceOpenPanel,
        onPressed: onPressed,
        style: _roundStyle(
          background: AppColors.lavender,
          foreground: AppColors.ink,
        ),
        icon: const Icon(Icons.graphic_eq_rounded),
      ),
    );
  }
}

class _JoinButton extends StatelessWidget {
  const _JoinButton({
    required this.label,
    required this.compact,
    required this.onPressed,
  });

  final String label;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.headset_mic_rounded, size: 20);
    if (compact) {
      return IconButton(
        tooltip: label,
        onPressed: onPressed,
        style: _roundStyle(
          background: AppColors.lavender,
          foreground: AppColors.ink,
        ),
        icon: icon,
      );
    }
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.lavender,
        foregroundColor: AppColors.ink,
        minimumSize: const Size(0, VoiceStrip.buttonSize),
        padding: const EdgeInsetsDirectional.only(start: 12, end: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.labelLarge,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.pillAll),
      ),
      icon: icon,
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// In public rooms, where the members row would hold voice: voice is for
/// private rooms. The icon alone (with the note as its label) when there
/// is little room.
class PublicVoiceNote extends StatelessWidget {
  const PublicVoiceNote({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: AppColors.mutedText, height: 1.25);
    const icon = Icon(
      Icons.headset_off_rounded,
      size: 18,
      color: AppColors.mutedText,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 96) {
          return Tooltip(
            message: l10n.voicePublicNote,
            triggerMode: TooltipTriggerMode.tap,
            child: Semantics(
              label: l10n.voicePublicNote,
              child: const Padding(padding: EdgeInsets.all(8), child: icon),
            ),
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                l10n.voicePublicNote,
                style: style,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Voice notices over the canvas: reconnecting, or left while the app was
/// in the background (with a button to rejoin).
class VoiceStatusNotice extends StatelessWidget {
  const VoiceStatusNotice({super.key, required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) => switch (voice.status) {
        VoiceStatus.reconnecting => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: LiveReconnectingPill(label: l10n.voiceReconnecting),
        ),
        VoiceStatus.droppedInBackground => _Pill(
          padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
          children: [
            const Icon(
              Icons.headset_off_rounded,
              size: 16,
              color: AppColors.mutedText,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.voiceDropped,
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
            ),
            TextButton(onPressed: voice.join, child: Text(l10n.voiceRejoin)),
          ],
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.children, required this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.pillAll,
            border: Border.all(color: AppColors.outline),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A1E1E24),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: padding,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }
}
