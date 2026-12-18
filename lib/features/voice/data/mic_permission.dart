import 'package:permission_handler/permission_handler.dart';

enum MicPermissionResult {
  granted,
  denied,

  /// Denied for good: only the app settings can change it.
  permanentlyDenied,
}

/// Asks for the microphone, only when the user turns it on.
abstract interface class MicPermission {
  Future<MicPermissionResult> request();

  /// Opens this app's page in the system settings.
  Future<void> openSettings();
}

class PlatformMicPermission implements MicPermission {
  const PlatformMicPermission();

  @override
  Future<MicPermissionResult> request() async {
    final status = await Permission.microphone.request();
    return switch (status) {
      PermissionStatus.granted ||
      PermissionStatus.limited ||
      PermissionStatus.provisional => MicPermissionResult.granted,
      PermissionStatus.permanentlyDenied ||
      PermissionStatus.restricted => MicPermissionResult.permanentlyDenied,
      PermissionStatus.denied => MicPermissionResult.denied,
    };
  }

  @override
  Future<void> openSettings() => openAppSettings();
}
