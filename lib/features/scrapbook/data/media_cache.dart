import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// The picture made for the share sheet. It stays in the cache directory,
/// because the app it was shared with may read it later.
const String kSharedPictureName = 'doodle-rooms-scrapbook.png';

/// Images kept on the device, so each is downloaded (or painted) once.
///
/// Best effort: when the storage is full or unreadable, images are simply
/// downloaded again. Never throws.
abstract interface class MediaCache {
  Future<Uint8List?> read(String path);
  Future<void> write(String path, Uint8List bytes);
  Future<void> remove(String path);

  /// Forgets the images of a board the user is no longer on.
  Future<void> removeBoard(String boardId);

  /// Forgets everything (after signing out).
  Future<void> clear();
}

/// Files in the app's cache directory: private to the app, not part of
/// backups, and the system may delete them when space runs out.
class FileMediaCache implements MediaCache {
  FileMediaCache({
    Future<Directory> Function()? directory,
    this.folder = 'board_media',
    this.maxBytes = 150 * 1024 * 1024,
  }) : _directory = directory ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _directory;

  /// Name of the folder in the cache directory.
  final String folder;

  /// Above this, the images used least recently go.
  final int maxBytes;

  Future<Directory> _folder() async =>
      Directory('${(await _directory()).path}${Platform.pathSeparator}$folder');

  static String _safe(String part) =>
      part.replaceAll(RegExp('[^A-Za-z0-9._-]'), '_');

  /// `<board id>/<item id>.jpg` as `board_media/<board id>/<item id>.jpg`.
  Future<File> _file(String path) async {
    final slash = path.indexOf('/');
    final folder = (await _folder()).path;
    final board = _safe(path.substring(0, slash < 0 ? 0 : slash))
        .replaceAll('.', '_');
    final name = _safe(path.substring(slash + 1));
    return File([folder, 'b_$board', 'i_$name'].join(Platform.pathSeparator));
  }

  static Future<T?> _quietly<T>(Future<T?> Function() action) async {
    try {
      return await action();
    } on Object {
      return null;
    }
  }

  @override
  Future<Uint8List?> read(String path) => _quietly(() async {
    final file = await _file(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    // Marks it as used, for [_trim].
    await _quietly(() => file.setLastModified(DateTime.now()));
    return bytes.isEmpty ? null : bytes;
  });

  @override
  Future<void> write(String path, Uint8List bytes) => _quietly(() async {
    final file = await _file(path);
    await file.parent.create(recursive: true);
    // A crash in between must not leave half an image.
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
    await _trim();
  });

  Future<void> _trim() async {
    final files = <(File, FileStat)>[];
    var total = 0;
    await for (final entity in (await _folder()).list(recursive: true)) {
      if (entity is! File) continue;
      final stat = await entity.stat();
      files.add((entity, stat));
      total += stat.size;
    }
    if (total <= maxBytes) return;
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (file, stat) in files) {
      if (total <= maxBytes) break;
      await _quietly(() => file.delete());
      total -= stat.size;
    }
  }

  @override
  Future<void> remove(String path) => _quietly(() async {
    final file = await _file(path);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> removeBoard(String boardId) => _quietly(() async {
    final folder = (await _file('$boardId/x')).parent;
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  @override
  Future<void> clear() => _quietly(() async {
    final root = (await _directory()).path;
    // The last shared picture, and the copy share_plus makes of it.
    for (final entity in <FileSystemEntity>[
      await _folder(),
      File('$root${Platform.pathSeparator}$kSharedPictureName'),
      Directory('$root${Platform.pathSeparator}share_plus'),
    ]) {
      await _quietly(() => entity.delete(recursive: true));
    }
  });
}
