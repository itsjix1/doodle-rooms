import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/scrapbook/data/media_cache.dart';
import 'package:doodle_rooms/features/scrapbook/data/media_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _path = 'board-1/item-1.jpg';

void main() {
  SupabaseMediaRepository repository(MockClientHandler handler) {
    final client = MockClient(handler);
    return SupabaseMediaRepository(
      SupabaseClient('http://localhost', 'public-key', httpClient: client),
      storageUrl: 'http://localhost/storage/v1',
      apiKey: 'public-key',
      httpClient: client,
      accessToken: () async => 'user-token',
    );
  }

  Matcher failsWith(BoardFailure failure) => throwsA(
    isA<BoardFailureException>().having((e) => e.failure, 'failure', failure),
  );

  http.Response storageError(String statusCode, String message) =>
      http.Response(
        jsonEncode({
          'statusCode': statusCode,
          'error': 'Error',
          'message': message,
        }),
        400,
      );

  group('upload', () {
    final bytes = Uint8List.fromList(List.generate(50000, (i) => i % 251));

    test('sends the file as the user and reports progress', () async {
      late http.Request sent;
      final progress = <double>[];
      await repository((request) async {
        sent = request;
        return http.Response('{"Key":"x"}', 200);
      }).upload(_path, bytes, onProgress: progress.add);

      expect(sent.method, 'POST');
      expect(
        sent.url.toString(),
        'http://localhost/storage/v1/object/board-media/$_path',
      );
      expect(sent.bodyBytes, bytes);
      expect(sent.headers['authorization'], 'Bearer user-token');
      expect(sent.headers['content-type'], startsWith('image/jpeg'));
      expect(sent.headers['x-upsert'], 'false');
      expect(progress.length, greaterThan(2));
      expect(progress, [...progress]..sort());
      expect(progress.last, 1);
    });

    test('a file that is already there counts as uploaded', () async {
      await repository(
        (_) async => storageError('409', 'The resource already exists'),
      ).upload(_path, bytes);
    });

    test('refusals and lost connections are told apart', () async {
      Future<void> uploadWith(MockClientHandler handler) =>
          repository(handler).upload(_path, bytes);

      await expectLater(
        uploadWith(
          (_) async =>
              storageError('403', 'new row violates row-level security policy'),
        ),
        failsWith(BoardFailure.uploadRefused),
      );
      await expectLater(
        uploadWith((_) async => storageError('413', 'Too large')),
        failsWith(BoardFailure.invalidItem),
      );
      await expectLater(
        uploadWith((_) async => http.Response('<html>', 503)),
        failsWith(BoardFailure.network),
      );
      await expectLater(
        uploadWith((_) async => throw http.ClientException('offline')),
        failsWith(BoardFailure.network),
      );
    });

    test('needs a session', () async {
      final client = MockClient((_) async => fail('must not be sent'));
      final repository = SupabaseMediaRepository(
        SupabaseClient('http://localhost', 'public-key', httpClient: client),
        storageUrl: 'http://localhost/storage/v1',
        apiKey: 'public-key',
        httpClient: client,
        accessToken: () async => null,
      );
      await expectLater(
        repository.upload(_path, bytes),
        failsWith(BoardFailure.notSignedIn),
      );
    });
  });

  group('download', () {
    test('uses a signed URL that soon expires', () async {
      final requests = <http.Request>[];
      final bytes = await repository((request) async {
        requests.add(request);
        return request.method == 'POST'
            ? http.Response(
                jsonEncode({
                  'signedURL': '/object/sign/board-media/$_path?token=t',
                }),
                200,
              )
            : http.Response.bytes([1, 2, 3], 200);
      }).download(_path);

      expect(bytes, [1, 2, 3]);
      expect(jsonDecode(requests.first.body), {'expiresIn': 120});
      expect(requests.last.url.queryParameters['token'], 't');
      // The URL is enough; the session does not travel with it.
      expect(requests.last.headers.keys, isNot(contains('authorization')));
    });

    test('a file that is gone', () async {
      await expectLater(
        repository((_) async => storageError('404', 'Object not found'))
            .download(_path),
        failsWith(BoardFailure.itemGone),
      );
    });
  });

  group('FileMediaCache', () {
    late Directory directory;
    late FileMediaCache cache;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('media_cache_test');
      cache = FileMediaCache(directory: () async => directory, maxBytes: 100);
    });
    tearDown(() => directory.delete(recursive: true));

    test('keeps files until they are removed', () async {
      expect(await cache.read('b1/a.jpg'), isNull);
      await cache.write('b1/a.jpg', Uint8List.fromList([1]));
      await cache.write('b1/b.jpg', Uint8List.fromList([2]));
      await cache.write('b2/a.jpg', Uint8List.fromList([3]));
      expect(await cache.read('b1/a.jpg'), [1]);
      expect(await cache.read('b2/a.jpg'), [3]);

      await cache.remove('b1/a.jpg');
      expect(await cache.read('b1/a.jpg'), isNull);
      expect(await cache.read('b1/b.jpg'), [2]);

      await cache.removeBoard('b1');
      expect(await cache.read('b1/b.jpg'), isNull);
      expect(await cache.read('b2/a.jpg'), [3]);

      await cache.clear();
      expect(await cache.read('b2/a.jpg'), isNull);
    });

    test('clearing also removes the last shared picture', () async {
      final shared = File('${directory.path}/$kSharedPictureName');
      final copy = File('${directory.path}/share_plus/$kSharedPictureName');
      await copy.parent.create();
      for (final file in [shared, copy]) {
        await file.writeAsBytes([1]);
      }
      final other = File('${directory.path}/other.txt');
      await other.writeAsBytes([1]);

      await cache.clear();
      expect(await shared.exists(), isFalse);
      expect(await copy.exists(), isFalse);
      expect(await other.exists(), isTrue);
    });

    test('a strange path cannot leave its folder', () async {
      await cache.write('../../evil.jpg', Uint8List.fromList([1]));
      final files = await directory
          .list(recursive: true)
          .where((e) => e is File)
          .toList();
      expect(files, hasLength(1));
      expect(
        files.single.absolute.path,
        startsWith(
          '${directory.absolute.path}${Platform.pathSeparator}board_media',
        ),
      );
    });

    test('the files used least recently make room', () async {
      Future<void> pause() =>
          Future<void>.delayed(const Duration(milliseconds: 1100));
      await cache.write('b/1.jpg', Uint8List(40));
      await pause();
      await cache.write('b/2.jpg', Uint8List(40));
      await pause();
      await cache.read('b/1.jpg');
      await pause();
      await cache.write('b/3.jpg', Uint8List(40));

      expect(await cache.read('b/2.jpg'), isNull);
      expect(await cache.read('b/1.jpg'), isNotNull);
      expect(await cache.read('b/3.jpg'), isNotNull);
    });

    test('an unusable directory is no problem', () async {
      final broken = FileMediaCache(
        directory: () async => throw const FileSystemException('no'),
      );
      await broken.write('b/1.jpg', Uint8List(1));
      expect(await broken.read('b/1.jpg'), isNull);
      await broken.clear();
    });
  });
}
