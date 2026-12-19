import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';

/// The private Storage bucket of scrapbook images.
const String kMediaBucket = 'board-media';

/// Files of scrapbook images, named `<board id>/<item id>.jpg`.
///
/// Every method throws [BoardFailureException] on failure.
abstract interface class MediaRepository {
  /// Uploads a JPEG. [onProgress] gets 0 to 1. A file that is already there
  /// counts as uploaded: names are made for one image and never reused, so
  /// it is this image from an attempt whose response was lost.
  Future<void> upload(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  });

  /// Fails with [BoardFailure.itemGone] when the file does not exist (or the
  /// user may not see it).
  Future<Uint8List> download(String path);

  Future<void> delete(String path);
}

/// Talks to the Storage API. Uploads go through [http] directly, because the
/// client library does not report progress.
class SupabaseMediaRepository implements MediaRepository {
  SupabaseMediaRepository(
    this._client, {
    required this._storageUrl,
    required this._apiKey,
    http.Client? httpClient,
    Future<String?> Function()? accessToken,
  }) : _http = httpClient ?? http.Client(),
       _accessTokenOverride = accessToken;

  /// Seconds a signed URL works: long enough to download one image on a slow
  /// connection. Nothing keeps the URL; the image itself is cached.
  static const int signedUrlSeconds = 120;

  static const Duration uploadTimeout = Duration(minutes: 2);
  static const Duration downloadTimeout = Duration(minutes: 1);
  static const int _chunkSize = 16 * 1024;

  final SupabaseClient _client;

  /// `https://<project>.supabase.co/storage/v1`
  final String _storageUrl;
  final String _apiKey;
  final http.Client _http;
  final Future<String?> Function()? _accessTokenOverride;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (error) {
      if (error is BoardFailureException) rethrow;
      throw BoardFailureException(mapMediaError(error), error);
    }
  }

  Future<String> _accessToken() async {
    final override = _accessTokenOverride;
    var token = override != null
        ? await override()
        : _client.auth.currentSession?.accessToken;
    if (override == null && (_client.auth.currentSession?.isExpired ?? false)) {
      final response = await _client.auth.refreshSession();
      token = response.session?.accessToken;
    }
    if (token == null) {
      throw const BoardFailureException(BoardFailure.notSignedIn);
    }
    return token;
  }

  @override
  Future<void> upload(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) => _guard(() async {
    final token = await _accessToken();
    final request =
        http.StreamedRequest(
            'POST',
            Uri.parse('$_storageUrl/object/$kMediaBucket/$path'),
          )
          ..contentLength = bytes.length
          ..headers.addAll({
            'apikey': _apiKey,
            'Authorization': 'Bearer $token',
            'Content-Type': 'image/jpeg',
            'cache-control': 'max-age=3600',
            // Never replaces a file.
            'x-upsert': 'false',
          });
    final sending = _http.send(request);
    // addStream() waits for the connection, so the progress is what was
    // handed to the network, not to a buffer.
    unawaited(
      request.sink
          .addStream(_chunks(bytes, onProgress))
          .then((_) => request.sink.close())
          // The error also arrives through [sending].
          .catchError((Object _) {}),
    );
    final response = await http.Response.fromStream(
      await sending.timeout(uploadTimeout),
    ).timeout(uploadTimeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      onProgress?.call(1);
      return;
    }
    final error = _storageError(response);
    if (error.statusCode == '409') return;
    throw error;
  });

  static Stream<List<int>> _chunks(
    Uint8List bytes,
    void Function(double)? onProgress,
  ) async* {
    for (var start = 0; start < bytes.length; start += _chunkSize) {
      final end = math.min(start + _chunkSize, bytes.length);
      yield Uint8List.sublistView(bytes, start, end);
      // Not quite 1 before the server confirmed.
      onProgress?.call(end / bytes.length * 0.97);
    }
  }

  static StorageException _storageError(http.Response response) {
    try {
      return StorageException.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
        '${response.statusCode}',
      );
    } on Object {
      return StorageException(
        'HTTP ${response.statusCode}',
        statusCode: '${response.statusCode}',
      );
    }
  }

  @override
  Future<Uint8List> download(String path) => _guard(() async {
    final url = await _client.storage
        .from(kMediaBucket)
        .createSignedUrl(path, signedUrlSeconds);
    final response = await _http.get(Uri.parse(url)).timeout(downloadTimeout);
    if (response.statusCode != 200) throw _storageError(response);
    return response.bodyBytes;
  });

  @override
  Future<void> delete(String path) =>
      _guard(() => _client.storage.from(kMediaBucket).remove([path]));
}

/// Maps an error of the Storage API to a [BoardFailure].
BoardFailure mapMediaError(Object error) {
  if (error is StorageException) {
    final message = error.message.toLowerCase();
    return switch (error.statusCode) {
      '404' => BoardFailure.itemGone,
      _ when message.contains('not found') => BoardFailure.itemGone,
      '401' => BoardFailure.notSignedIn,
      _ when message.contains('jwt') => BoardFailure.notSignedIn,
      '403' => BoardFailure.uploadRefused,
      '413' || '415' => BoardFailure.invalidItem,
      '429' || '500' || '502' || '503' || '504' => BoardFailure.network,
      _ => BoardFailure.unknown,
    };
  }
  return mapBoardError(error);
}
