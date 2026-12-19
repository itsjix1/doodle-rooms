import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// The device has no camera app or the picker could not open.
class PhotoSourceException implements Exception {
  const PhotoSourceException([this.cause]);

  final Object? cause;

  @override
  String toString() => 'PhotoSourceException(cause: $cause)';
}

/// Where photos come from. Both return null when the user changes their mind,
/// and throw [PhotoSourceException] when it does not work.
abstract interface class PhotoSource {
  /// Lets the user choose one photo. The system photo picker shows them, so
  /// the app needs no permission and only ever sees the chosen one.
  Future<Uint8List?> pickFromGallery();

  /// Takes a photo. The camera permission must have been granted.
  Future<Uint8List?> takePhoto();
}

class PlatformPhotoSource implements PhotoSource {
  PlatformPhotoSource([ImagePicker? picker])
    : _picker = picker ?? ImagePicker() {
    // Off by default before Android 16: the old picker would open instead.
    if (ImagePickerPlatform.instance case final ImagePickerAndroid android) {
      android.useAndroidPhotoPicker = true;
    }
  }

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pickFromGallery() => _pick(ImageSource.gallery);

  @override
  Future<Uint8List?> takePhoto() => _pick(ImageSource.camera);

  Future<Uint8List?> _pick(ImageSource source) async {
    try {
      // No size or quality here: the plugin would copy the EXIF data, GPS
      // position included, into the smaller picture (see processImage).
      final file = await _picker.pickImage(
        source: source,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      // The plugin's copy still has the metadata; it is not needed any more.
      try {
        await File(file.path).delete();
      } on FileSystemException {
        // In the cache directory: the system clears it sooner or later.
      }
      return bytes;
    } on PlatformException catch (error) {
      throw PhotoSourceException(error);
    } on FileSystemException catch (error) {
      throw PhotoSourceException(error);
    }
  }
}
