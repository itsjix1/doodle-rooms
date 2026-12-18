import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/voice_controller.dart';
import '../domain/voice_failure.dart';

extension VoiceFailureText on AppLocalizations {
  String voiceFailureMessage(VoiceFailure failure) => switch (failure) {
    VoiceFailure.notAuthenticated => voiceFailureNotAuthenticated,
    VoiceFailure.notAMember => voiceFailureNotAMember,
    VoiceFailure.boardClosed => voiceFailureBoardClosed,
    VoiceFailure.voiceNotAvailable => voicePublicNote,
    VoiceFailure.rateLimited => voiceFailureRateLimited,
    VoiceFailure.network => voiceFailureNetwork,
    VoiceFailure.unknown => voiceFailureUnknown,
  };
}

/// Turns the microphone on or off; when the permission was refused,
/// explains why it is needed and offers the app settings.
Future<void> toggleMicrophone(
  BuildContext context,
  VoiceController voice,
) async {
  final result = await voice.toggleMic();
  if (result == MicToggleResult.done || !context.mounted) return;
  final l10n = AppLocalizations.of(context);
  final openSettings = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.mic_off_rounded),
      title: Text(l10n.voicePermissionTitle),
      content: Text(l10n.voicePermissionMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.voiceNotNow),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.voiceOpenSettings),
        ),
      ],
    ),
  );
  if (openSettings ?? false) await voice.openMicSettings();
}
