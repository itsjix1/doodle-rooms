import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/scrapbook/data/board_items_repository.dart';
import 'package:doodle_rooms/features/scrapbook/data/camera_permission.dart';
import 'package:doodle_rooms/features/scrapbook/data/image_processor.dart';
import 'package:doodle_rooms/features/scrapbook/data/media_cache.dart';
import 'package:doodle_rooms/features/scrapbook/data/media_repository.dart';
import 'package:doodle_rooms/features/scrapbook/data/photo_source.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:image/image.dart' as img;

/// Items of scrapbooks in memory, with the rules of the database: it gives
/// out versions and layers, ignores older writes, and forgets nothing about
/// deleted items. Several users can share one through [as].
class FakeItemsServer {
  final Map<String, Map<String, BoardItem>> boards = {};
  final Map<String, Set<String>> deleted = {};

  /// The next write calls fail with these, one per call, before anything is
  /// stored.
  final List<BoardFailure> failures = [];

  /// The next write calls work, but their answer is lost.
  final List<BoardFailure> lostResponses = [];
  BoardFailure? fetchFailure;

  /// When set, requests take this long to arrive, and answers to come back.
  Duration Function()? latency;

  Future<void> travel() async {
    final latency = this.latency;
    if (latency != null) await Future<void>.delayed(latency());
  }

  /// When set, write calls wait for it.
  Completer<void>? writeGate;

  /// When set, fetches take their snapshot and then wait for it.
  Completer<void>? fetchGate;

  final List<BoardItem> upserts = [];
  final List<String> deletes = [];
  int fetches = 0;

  /// Image files that exist; null accepts every image.
  Set<String>? files;

  FakeBoardItemsRepository as(String userId) =>
      FakeBoardItemsRepository(this, userId);

  Map<String, BoardItem> of(String boardId) => boards[boardId] ??= {};

  BoardItem? item(String boardId, String id) => of(boardId)[id];

  /// Adds an item that is already saved.
  BoardItem seed(String boardId, BoardItem item) => of(boardId)[item.id] = item;
}

class FakeBoardItemsRepository implements BoardItemsRepository {
  FakeBoardItemsRepository(this.server, this.userId);

  final FakeItemsServer server;
  final String userId;

  Never _fail(BoardFailure failure) => throw BoardFailureException(failure);

  Future<T> _write<T>(T Function() body) async {
    await server.writeGate?.future;
    await server.travel();
    if (server.failures.isNotEmpty) _fail(server.failures.removeAt(0));
    final result = body();
    await server.travel();
    if (server.lostResponses.isNotEmpty) {
      _fail(server.lostResponses.removeAt(0));
    }
    return result;
  }

  @override
  Future<List<BoardItem>> fetchItems(String boardId) async {
    server.fetches++;
    await server.travel();
    final items = server.of(boardId).values.toList()
      ..sort((a, b) => a.z.compareTo(b.z));
    await server.fetchGate?.future;
    await server.travel();
    if (server.fetchFailure != null) _fail(server.fetchFailure!);
    return items;
  }

  @override
  Future<BoardItem> upsertItem(String boardId, BoardItem item) async {
    server.upserts.add(item);
    return _write(() {
      final items = server.of(boardId);
      if (server.deleted[boardId]?.contains(item.id) ?? false) {
        _fail(BoardFailure.itemGone);
      }
      final known = items[item.id];
      if (known == null) {
        if (items.length >= kMaxBoardItems) _fail(BoardFailure.itemLimit);
        if (item.content case ImageContent(:final path)) {
          if (items.values.where((i) => i.isImage).length >= kMaxBoardImages) {
            _fail(BoardFailure.imageLimit);
          }
          if (!(server.files?.contains(path) ?? true)) {
            _fail(BoardFailure.uploadRefused);
          }
        }
        final top = items.values.fold(0, (z, i) => i.z > z ? i.z : z);
        return items[item.id] = BoardItem(
          id: item.id,
          authorId: userId,
          content: item.content,
          transform: item.transform,
          z: top + 1,
          version: 1,
        );
      }
      if (item.version <= known.version) return known;
      if (item.content != known.content && known.authorId != userId) {
        _fail(BoardFailure.notItemAuthor);
      }
      if (item.content == known.content && item.transform == known.transform) {
        return known;
      }
      return items[item.id] = known.copyWith(
        content: item.content,
        transform: item.transform,
        version: known.version + 1,
      );
    });
  }

  @override
  Future<BoardItem> reorderItem(String boardId, String itemId, ItemOrder to) =>
      _write(() {
        final items = server.of(boardId);
        final known = items[itemId] ?? _fail(BoardFailure.itemGone);
        final others = items.values.where((i) => i.id != itemId);
        final zs = [for (final i in others) i.z]..sort();
        if (zs.isEmpty) return known;
        return items[itemId] = known.copyWith(
          z: to == ItemOrder.front ? zs.last + 1 : zs.first - 1,
          version: known.version + 1,
        );
      });

  @override
  Future<void> deleteItem(String boardId, String itemId) {
    server.deletes.add(itemId);
    return _write(() {
      server.of(boardId).remove(itemId);
      (server.deleted[boardId] ??= {}).add(itemId);
    });
  }
}

/// Storage in memory.
class FakeMediaRepository implements MediaRepository {
  final Map<String, Uint8List> files = {};

  /// The next uploads fail with these, one per call.
  final List<BoardFailure> uploadFailures = [];
  final List<BoardFailure> downloadFailures = [];

  /// When set, uploads report half their progress and wait for it.
  Completer<void>? uploadGate;

  final List<String> uploads = [];
  final List<String> downloads = [];
  final List<String> deletes = [];

  @override
  Future<void> upload(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    uploads.add(path);
    onProgress?.call(0.5);
    await uploadGate?.future;
    if (uploadFailures.isNotEmpty) {
      throw BoardFailureException(uploadFailures.removeAt(0));
    }
    files[path] = bytes;
    onProgress?.call(1);
  }

  @override
  Future<Uint8List> download(String path) async {
    downloads.add(path);
    if (downloadFailures.isNotEmpty) {
      throw BoardFailureException(downloadFailures.removeAt(0));
    }
    return files[path] ??
        (throw const BoardFailureException(BoardFailure.itemGone));
  }

  @override
  Future<void> delete(String path) async {
    deletes.add(path);
    files.remove(path);
  }
}

class MemoryMediaCache implements MediaCache {
  final Map<String, Uint8List> files = {};
  int clears = 0;

  @override
  Future<Uint8List?> read(String path) async => files[path];

  @override
  Future<void> write(String path, Uint8List bytes) async => files[path] = bytes;

  @override
  Future<void> remove(String path) async => files.remove(path);

  @override
  Future<void> removeBoard(String boardId) async =>
      files.removeWhere((path, _) => path.startsWith('$boardId/'));

  @override
  Future<void> clear() async {
    clears++;
    files.clear();
  }
}

class FakePhotoSource implements PhotoSource {
  /// What the user picks; null when they change their mind.
  Uint8List? photo;
  bool fails = false;
  int galleryCalls = 0;
  int cameraCalls = 0;

  Uint8List? _pick() => fails ? throw const PhotoSourceException() : photo;

  @override
  Future<Uint8List?> pickFromGallery() async {
    galleryCalls++;
    return _pick();
  }

  @override
  Future<Uint8List?> takePhoto() async {
    cameraCalls++;
    return _pick();
  }
}

class FakeCameraPermission implements CameraPermission {
  bool granted = false;
  CameraPermissionResult answer = CameraPermissionResult.granted;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<CameraPermissionResult> request() async {
    requests++;
    granted = answer == CameraPermissionResult.granted;
    return answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// Everything a scrapbook room needs from outside.
class FakeScrapbook {
  final FakeItemsServer server = FakeItemsServer();
  final FakeMediaRepository media = FakeMediaRepository();
  final MemoryMediaCache cache = MemoryMediaCache();
  final FakePhotoSource photos = FakePhotoSource();
  final FakeCameraPermission camera = FakeCameraPermission();

  /// Pictures sent to the share sheet.
  final List<Uint8List> shared = [];

  /// Stands in for [processImage], which needs a real engine and an isolate:
  /// "decodes" any bytes but empty ones.
  Future<ProcessedImage> process(Uint8List source) async {
    if (source.isEmpty) throw const UnreadableImageException();
    return ProcessedImage(bytes: source, width: 400, height: 300);
  }
}

/// A plain JPEG of one colour.
Uint8List solidJpeg(int width, int height, ui.Color color) {
  final image = img.Image(width: width, height: height);
  img.fill(
    image,
    color: img.ColorRgb8(
      (color.r * 255).round(),
      (color.g * 255).round(),
      (color.b * 255).round(),
    ),
  );
  return img.encodeJpg(image, quality: 95);
}
