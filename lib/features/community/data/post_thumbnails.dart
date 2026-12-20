import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../canvas/domain/stroke.dart';
import '../../scrapbook/data/media_cache.dart';
import '../../scrapbook/rendering/scrapbook_export.dart';

/// Pixels per logical unit in a thumbnail (540 x 720 pixels): sharp in two
/// columns on a phone.
const double kThumbnailScale = 0.5;

/// Paints strokes into a PNG.
typedef RenderThumbnail = Future<Uint8List> Function(List<Stroke> strokes);

Future<Uint8List> renderThumbnail(List<Stroke> strokes) => renderScrapbookPng(
  strokes: strokes,
  items: const [],
  loadImage: (_, _) async => null,
  scale: kThumbnailScale,
);

/// Small pictures of posts. They are painted on this device from the strokes
/// of the post, and kept in [_cache] so that each is made once.
class PostThumbnails {
  PostThumbnails({
    required this._loadStrokes,
    required this._cache,
    this._render = renderThumbnail,
  });

  /// Drawings loaded and painted at the same time. The others wait, so that
  /// scrolling stays smooth.
  static const int maxRunning = 2;

  final Future<List<Stroke>> Function(String postId) _loadStrokes;
  final MediaCache _cache;
  final RenderThumbnail _render;

  final Map<String, Future<Uint8List>> _loading = {};
  final Queue<Completer<void>> _waiting = Queue();
  int _running = 0;

  static String _path(String postId) => 'posts/$postId.png';

  /// The picture of a post. [isWanted] is asked when its turn comes: when it
  /// says no (it was scrolled away), nothing is loaded and this throws
  /// [ThumbnailSkipped].
  Future<Uint8List> load(String postId, {bool Function()? isWanted}) async {
    while (true) {
      final running = _loading[postId];
      if (running == null) break;
      try {
        return await running;
      } on ThumbnailSkipped {
        // Whoever asked first is gone, this one is not.
      }
    }
    final future = _load(postId, isWanted);
    _loading[postId] = future;
    try {
      return await future;
    } finally {
      _loading.remove(postId)?.ignore();
    }
  }

  Future<Uint8List> _load(String postId, bool Function()? isWanted) async {
    final cached = await _cache.read(_path(postId));
    if (cached != null) return cached;
    if (_running >= maxRunning) {
      final turn = Completer<void>();
      _waiting.add(turn);
      // Whoever finished passes its place on.
      await turn.future;
    } else {
      _running++;
    }
    try {
      if (isWanted != null && !isWanted()) throw const ThumbnailSkipped();
      final png = await _render(await _loadStrokes(postId));
      await _cache.write(_path(postId), png);
      return png;
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  /// Forgets the picture of a post this user must not (or does not want to)
  /// see any more.
  Future<void> remove(String postId) => _cache.remove(_path(postId));
}

/// Nobody was waiting for the picture any more.
class ThumbnailSkipped implements Exception {
  const ThumbnailSkipped();
}
