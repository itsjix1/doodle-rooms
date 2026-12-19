import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/env.dart';
import '../../auth/application/auth_providers.dart';
import '../data/board_items_repository.dart';
import '../data/camera_permission.dart';
import '../data/image_processor.dart';
import '../data/media_cache.dart';
import '../data/media_repository.dart';
import '../data/photo_source.dart';

final boardItemsRepositoryProvider = Provider<BoardItemsRepository>(
  (ref) => SupabaseBoardItemsRepository(ref.watch(supabaseClientProvider)),
);

final mediaRepositoryProvider = Provider<MediaRepository>(
  (ref) => SupabaseMediaRepository(
    ref.watch(supabaseClientProvider),
    storageUrl: '${Env.supabaseUrl.trim()}/storage/v1',
    apiKey: Env.supabasePublishableKey.trim(),
  ),
);

final mediaCacheProvider = Provider<MediaCache>((ref) => FileMediaCache());

final photoSourceProvider = Provider<PhotoSource>(
  (ref) => PlatformPhotoSource(),
);

final cameraPermissionProvider = Provider<CameraPermission>(
  (ref) => const PlatformCameraPermission(),
);

final imageProcessorProvider = Provider<ImageProcessor>((ref) => processImage);

/// Opens the system share sheet with a PNG. Replaced in tests.
typedef ShareImage = Future<void> Function(Uint8List png, {String? subject});

final shareImageProvider = Provider<ShareImage>(
  (ref) => (png, {subject}) async {
    // Always the same name, so shared pictures do not pile up.
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}doodle-rooms-scrapbook.png',
    );
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        subject: subject,
      ),
    );
  },
);
