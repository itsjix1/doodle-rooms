import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/stroke.dart';
import '../domain/stroke_brush.dart';

/// Unsaved strokes kept on the device between visits to a board.
abstract interface class DraftStore {
  /// The draft saved under [key], or an empty list.
  Future<List<Stroke>> load(String key);

  /// Replaces the draft under [key]; an empty list removes it.
  Future<void> save(String key, List<Stroke> strokes);

  Future<void> clear(String key);

  /// Removes the drafts whose key starts with [prefix], except the one under
  /// [keep].
  Future<void> clearOthers(String prefix, {String? keep});

  /// Removes every draft of [userId] (see [draftKey]).
  Future<void> clearUser(String userId);
}

/// Drafts belong to one user on one board: another account signed in on
/// the same phone never sees them.
String draftKey({required String userId, required String boardId}) =>
    '${_userPrefix(userId)}$boardId';

/// What every [draftKey] of [userId] starts with.
String _userPrefix(String userId) => '${userId}_';

/// One JSON file per draft in the app support directory.
///
/// Writes go to a temporary file that then replaces the draft, so a crash
/// mid-write leaves the previous draft intact; writes for the same key
/// never overlap.
class FileDraftStore implements DraftStore {
  FileDraftStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static const int _version = 1;

  final Future<Directory> Function() _directory;
  final Map<String, Future<void>> _pending = {};

  Future<Directory> _folder() async {
    final base = await _directory();
    return Directory('${base.path}${Platform.pathSeparator}board_drafts');
  }

  static String _safeName(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<File> _file(String key) async {
    final folder = await _folder();
    return File(
      '${folder.path}${Platform.pathSeparator}${_safeName(key)}.json',
    );
  }

  /// Runs [action] after the previous write for [key].
  Future<void> _serial(String key, Future<void> Function() action) {
    final previous = _pending[key] ?? Future<void>.value();
    final next = previous.then((_) => action(), onError: (_) => action());
    _pending[key] = next;
    return next.whenComplete(() {
      if (identical(_pending[key], next)) _pending.remove(key);
    });
  }

  @override
  Future<List<Stroke>> load(String key) async {
    await _pending[key];
    final file = await _file(key);
    if (!await file.exists()) return const [];
    try {
      final json = jsonDecode(await file.readAsString()) as Map;
      if (json['v'] != _version) return const [];
      return [
        for (final item in json['strokes'] as List<dynamic>)
          _fromDraft(Map<String, dynamic>.from(item as Map)),
      ];
    } on Object {
      // A damaged draft is not worth a crash.
      await _deleteQuietly(file);
      return const [];
    }
  }

  /// Drafts are never of a newer version. A brush this one does not know is
  /// gone, and the server would refuse the stroke: it becomes a plain line.
  static Stroke _fromDraft(Map<String, dynamic> json) => Stroke.fromJson(
    StrokeBrush.byId(parseBrushId(json['brush'])) == null
        ? (json..remove('brush'))
        : json,
  );

  @override
  Future<void> save(String key, List<Stroke> strokes) {
    if (strokes.isEmpty) return clear(key);
    final content = jsonEncode({
      'v': _version,
      'strokes': [for (final s in strokes) s.toJson()],
    });
    return _serial(key, () async {
      final file = await _file(key);
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(content, flush: true);
      await temp.rename(file.path);
    });
  }

  @override
  Future<void> clear(String key) => _serial(key, () async {
    await _deleteQuietly(await _file(key));
  });

  @override
  Future<void> clearUser(String userId) => clearOthers(_userPrefix(userId));

  @override
  Future<void> clearOthers(String prefix, {String? keep}) async {
    // Let writes that already started finish, so none reappears after.
    await Future.wait([
      for (final MapEntry(:key, :value) in _pending.entries.toList())
        if (key.startsWith(prefix) && key != keep)
          value.then((_) {}, onError: (_) {}),
    ]);
    final folder = await _folder();
    if (!await folder.exists()) return;
    final safePrefix = _safeName(prefix);
    final kept = keep == null ? null : '${_safeName(keep)}.json';
    await for (final entry in folder.list()) {
      final name = entry.path.split(Platform.pathSeparator).last;
      if (entry is File && name.startsWith(safePrefix) && name != kept) {
        await _deleteQuietly(entry);
      }
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
