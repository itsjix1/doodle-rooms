import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../boards/domain/board_failure.dart';
import '../data/media_cache.dart';
import '../data/media_repository.dart';

enum ItemImageState {
  loading,
  ready,

  /// Not loaded yet; it is tried again after a while.
  failed,

  /// The file does not exist any more.
  missing,
}

class _Entry {
  ItemImageState state = ItemImageState.loading;
  ui.Image? image;
  int failures = 0;
  Timer? retry;
}

/// Decoded images of one scrapbook, loaded when first asked for: from the
/// device's cache, or else from Storage with a short-lived signed URL.
///
/// Notifies its listeners when an image is ready or failed.
class ItemImages extends ChangeNotifier {
  ItemImages({
    required this._media,
    required this._cache,
    this.localBytes,
    this.maxParallel = 4,
    this.retryDelay = const Duration(seconds: 4),
  });

  /// Longest side decoded for the screen. A full board has 20 images: at
  /// their full size they would take 150 MB of memory.
  static const int displaySide = 1024;

  final MediaRepository _media;
  final MediaCache _cache;

  /// Photos that are still being uploaded from this device.
  final Uint8List? Function(String path)? localBytes;
  final int maxParallel;
  final Duration retryDelay;

  final Map<String, _Entry> _entries = {};
  final Queue<String> _queue = Queue();
  int _running = 0;
  bool _disposed = false;

  /// The image at [path] when it is ready; asks for it otherwise.
  ui.Image? imageFor(String path) {
    final entry = _entries[path];
    if (entry == null) {
      _entries[path] = _Entry();
      _queue.add(path);
      _next();
      return null;
    }
    return entry.image;
  }

  ItemImageState stateOf(String path) =>
      _entries[path]?.state ?? ItemImageState.loading;

  /// Forgets every image not in [paths].
  void retain(Set<String> paths) {
    final gone = _entries.keys.where((path) => !paths.contains(path)).toList();
    for (final path in gone) {
      final entry = _entries.remove(path)!;
      entry.retry?.cancel();
      entry.image?.dispose();
      _queue.remove(path);
    }
  }

  void _next() {
    while (_running < maxParallel && _queue.isNotEmpty && !_disposed) {
      final path = _queue.removeFirst();
      final entry = _entries[path];
      if (entry == null) continue;
      _running++;
      unawaited(
        _load(path, entry).whenComplete(() {
          _running--;
          _next();
        }),
      );
    }
  }

  Future<void> _load(String path, _Entry entry) async {
    try {
      await _decodeInto(path, entry, await loadBytes(path));
    } on BoardFailureException catch (error) {
      if (!_owns(path, entry) || entry.image != null) return;
      if (error.failure == BoardFailure.itemGone) {
        entry.state = ItemImageState.missing;
      } else {
        entry.state = ItemImageState.failed;
        final delay = retryDelay * (1 << math.min(entry.failures++, 5));
        entry.retry = Timer(delay, () {
          if (!_owns(path, entry)) return;
          entry.state = ItemImageState.loading;
          _queue.add(path);
          _next();
        });
      }
      notifyListeners();
    }
  }

  bool _owns(String path, _Entry entry) =>
      !_disposed && identical(_entries[path], entry);

  /// The file at [path] as it was uploaded. Throws [BoardFailureException].
  Future<Uint8List> loadBytes(String path) async {
    final cached = localBytes?.call(path) ?? await _cache.read(path);
    if (cached != null) return cached;
    final bytes = await _media.download(path);
    unawaited(_cache.write(path, bytes));
    return bytes;
  }

  Future<void> _decodeInto(String path, _Entry entry, Uint8List bytes) async {
    ui.Image? image;
    try {
      image = await decodeImage(bytes, maxSide: displaySide);
    } on Object {
      // Not an image: nothing to show, and the copy here is of no use.
      unawaited(_cache.remove(path));
    }
    if (!_owns(path, entry)) {
      image?.dispose();
      return;
    }
    entry.image?.dispose();
    entry
      ..image = image
      ..state = image == null ? ItemImageState.missing : ItemImageState.ready;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _queue.clear();
    for (final entry in _entries.values) {
      entry.retry?.cancel();
      entry.image?.dispose();
    }
    _entries.clear();
    super.dispose();
  }
}

/// Decodes [bytes], at most [maxSide] pixels on the long side when given.
Future<ui.Image> decodeImage(Uint8List bytes, {int? maxSide}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final longSide = math.max(width, height);
      if (maxSide == null || longSide <= maxSide) {
        return const ui.TargetImageSize();
      }
      final ratio = maxSide / longSide;
      return ui.TargetImageSize(
        width: math.max(1, (width * ratio).round()),
        height: math.max(1, (height * ratio).round()),
      );
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
