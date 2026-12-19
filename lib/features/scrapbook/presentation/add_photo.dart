import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../data/camera_permission.dart';
import '../data/photo_source.dart';

/// Makes sure the camera may be used. Says what it is for before the system
/// asks, and what to do after a refusal.
Future<bool> ensureCameraPermission(
  BuildContext context,
  CameraPermission permission,
) async {
  if (await permission.isGranted()) return true;
  if (!context.mounted) return false;
  final l10n = AppLocalizations.of(context);
  final goOn = await _ask(
    context,
    icon: Icons.photo_camera_outlined,
    title: l10n.cameraRationaleTitle,
    message: l10n.cameraRationaleMessage,
    confirm: l10n.cameraRationaleContinue,
  );
  if (!goOn) return false;
  final result = await permission.request();
  if (result == CameraPermissionResult.granted) return true;
  if (!context.mounted) return false;
  if (result == CameraPermissionResult.denied) {
    _message(context, l10n.cameraDenied);
    return false;
  }
  final openSettings = await _ask(
    context,
    icon: Icons.no_photography_outlined,
    title: l10n.cameraBlockedTitle,
    message: l10n.cameraBlockedMessage,
    confirm: l10n.voiceOpenSettings,
  );
  if (openSettings) await permission.openSettings();
  return false;
}

/// Gets a photo from the gallery or the camera. Null when there is none; a
/// message then says why, unless the user changed their mind.
Future<Uint8List?> pickPhoto(
  BuildContext context, {
  required PhotoSource source,
  required CameraPermission permission,
  required bool camera,
}) async {
  if (camera && !await ensureCameraPermission(context, permission)) return null;
  try {
    return camera ? await source.takePhoto() : await source.pickFromGallery();
  } on PhotoSourceException {
    if (context.mounted) {
      _message(context, AppLocalizations.of(context).photoSourceFailed);
    }
    return null;
  }
}

Future<bool> _ask(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirm,
}) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.background,
          icon: Icon(icon),
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.voiceNotNow),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirm),
            ),
          ],
        ),
      ) ??
      false;
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
