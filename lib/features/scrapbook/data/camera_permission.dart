import 'package:permission_handler/permission_handler.dart';

enum CameraPermissionResult {
  granted,
  denied,

  /// Denied for good: only the app settings can change it.
  permanentlyDenied,
}

/// Asks for the camera, only when the user wants to take a photo.
abstract interface class CameraPermission {
  Future<bool> isGranted();
  Future<CameraPermissionResult> request();

  /// Opens this app's page in the system settings.
  Future<void> openSettings();
}

class PlatformCameraPermission implements CameraPermission {
  const PlatformCameraPermission();

  @override
  Future<bool> isGranted() => Permission.camera.isGranted;

  @override
  Future<CameraPermissionResult> request() async {
    final status = await Permission.camera.request();
    return switch (status) {
      PermissionStatus.granted ||
      PermissionStatus.limited ||
      PermissionStatus.provisional => CameraPermissionResult.granted,
      PermissionStatus.permanentlyDenied ||
      PermissionStatus.restricted => CameraPermissionResult.permanentlyDenied,
      PermissionStatus.denied => CameraPermissionResult.denied,
    };
  }

  @override
  Future<void> openSettings() => openAppSettings();
}
