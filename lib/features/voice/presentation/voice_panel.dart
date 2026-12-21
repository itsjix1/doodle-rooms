import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/domain/profile.dart' show parseHexColor;
import '../../boards/domain/board.dart';
import '../../boards/domain/room_people.dart';
import '../application/voice_controller.dart';
import '../data/voice_room.dart';
import 'speaking_ring.dart';
import 'voice_actions.dart';

Future<void> showVoicePanel(
  BuildContext context, {
  required VoiceController voice,
  required ValueListenable<RoomPeople> people,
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
    builder: (_) => VoicePanel(voice: voice, people: people),
  );
}

/// Who is in voice, with each one's speaking state, and a volume slider
/// and mute button that change what this device plays only. Closes by
/// itself when voice ends.
///
/// Like the members row: someone on the board but not in the room is
/// greyed and said to be away; someone no longer on the board is left out.
class VoicePanel extends StatefulWidget {
  const VoicePanel({super.key, required this.voice, required this.people});

  final VoiceController voice;

  /// The board's members (for their current names and colours) and who is
  /// in the room, kept up to date by the room.
  final ValueListenable<RoomPeople> people;

  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel> {
  @override
  void initState() {
    super.initState();
    widget.voice.addListener(_changed);
    widget.people.addListener(_peopleChanged);
  }

  @override
  void dispose() {
    widget.voice.removeListener(_changed);
    widget.people.removeListener(_peopleChanged);
    super.dispose();
  }

  void _peopleChanged() {
    if (mounted) setState(() {});
  }

  void _changed() {
    if (!mounted) return;
    if (!widget.voice.isInVoice) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final voice = widget.voice;
    final room = widget.people.value;
    final people = [
      for (final p in voice.participants)
        // Gone from the board: not shown, like in the members row.
        if (p.isLocal || room.members.isEmpty || room.memberOf(p.id) != null) p,
    ];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.voiceTitle, style: textTheme.titleLarge),
                        Text(
                          l10n.voiceInCount(people.length),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _PanelToggle(
                    selected: voice.micOn,
                    selectedColor: AppColors.teal,
                    icon: Icons.mic_off_rounded,
                    selectedIcon: Icons.mic_rounded,
                    label: voice.micOn
                        ? l10n.voiceMicTurnOff
                        : l10n.voiceMicTurnOn,
                    onPressed: () => toggleMicrophone(context, voice),
                  ),
                  const SizedBox(width: 8),
                  _PanelToggle(
                    selected: voice.deafened,
                    selectedColor: AppColors.ink,
                    icon: Icons.headset_rounded,
                    selectedIcon: Icons.headset_off_rounded,
                    label: voice.deafened
                        ? l10n.voiceUndeafen
                        : l10n.voiceDeafen,
                    onPressed: voice.toggleDeafen,
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: l10n.voiceLeave,
                    onPressed: voice.leave,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: AppColors.white,
                    ),
                    icon: const Icon(Icons.call_end_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: people.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) => _PersonTile(
                  person: people[index],
                  member: room.memberOf(people[index].id),
                  away:
                      !people[index].isLocal &&
                      room.isInRoom(people[index].id) == false,
                  voice: voice,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.mutedText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.voiceLocalNote,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedText,
                      ),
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
}

class _PanelToggle extends StatelessWidget {
  const _PanelToggle({
    required this.selected,
    required this.selectedColor,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.onPressed,
  });

  final bool selected;
  final Color selectedColor;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      isSelected: selected,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: selected ? selectedColor : AppColors.white,
        foregroundColor: selected ? AppColors.white : AppColors.ink,
        side: selected ? null : const BorderSide(color: AppColors.outline),
      ),
      icon: Icon(icon),
      selectedIcon: Icon(selectedIcon),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.person,
    required this.member,
    required this.away,
    required this.voice,
  });

  final VoiceParticipantInfo person;
  final BoardMember? member;

  /// On the board but not in the room now: greyed.
  final bool away;
  final VoiceController voice;

  static const double avatarSize = 40;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = (member?.displayName ?? person.name).trim();
    final color = member?.avatarColor ?? parseHexColor(person.color);
    final muted = voice.isMuted(person.id);
    final volume = voice.volumeOf(person.id);
    final status = person.isSpeaking
        ? l10n.voiceSpeaking
        : !person.isLocal && muted
        ? l10n.voiceMutedForYou
        : person.micOn
        ? l10n.voiceMicOn
        : l10n.voiceMicOff;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: AppColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedOpacity(
                  opacity: away ? 0.45 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: SpeakingRing(
                    speaking: person.isSpeaking,
                    size: avatarSize,
                    child: _Avatar(name: name, color: color),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.isLocal ? l10n.voiceYou(name) : name,
                        semanticsLabel: away
                            ? l10n.memberOfflineLabel(name)
                            : null,
                        style: textTheme.titleSmall?.copyWith(
                          color: away ? AppColors.mutedText : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: [
                          Icon(
                            person.micOn
                                ? Icons.mic_rounded
                                : Icons.mic_off_rounded,
                            size: 14,
                            color: person.isSpeaking
                                ? SpeakingRing.color
                                : AppColors.mutedText,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              status,
                              style: textTheme.bodySmall?.copyWith(
                                color: person.isSpeaking
                                    ? SpeakingRing.color
                                    : AppColors.mutedText,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!person.isLocal)
                  IconButton(
                    tooltip: muted
                        ? l10n.voiceUnmuteMember(name)
                        : l10n.voiceMuteMember(name),
                    isSelected: muted,
                    onPressed: () => voice.toggleMute(person.id),
                    icon: const Icon(Icons.volume_up_rounded),
                    selectedIcon: const Icon(
                      Icons.volume_off_rounded,
                      color: AppColors.error,
                    ),
                  ),
              ],
            ),
            if (!person.isLocal)
              Row(
                children: [
                  const SizedBox(width: avatarSize + 4),
                  Expanded(
                    child: Semantics(
                      label: l10n.voiceVolumeOf(name),
                      child: Slider(
                        value: volume,
                        divisions: 20,
                        label: '${(volume * 100).round()}%',
                        semanticFormatterCallback: (value) =>
                            '${(value * 100).round()}%',
                        onChanged: muted
                            ? null
                            : (value) => voice.setVolume(person.id, value),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(volume * 100).round()}%',
                      style: textTheme.labelMedium?.copyWith(
                        color: muted ? AppColors.mutedText : AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _PersonTile.avatarSize,
      height: _PersonTile.avatarSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.surface, width: 2),
      ),
      child: name.isEmpty
          ? const Icon(Icons.person_rounded, color: AppColors.ink)
          : Text(
              name.characters.first,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: AppColors.ink),
            ),
    );
  }
}
