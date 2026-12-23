import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_strokes_repository.dart';

const _board = 'board-1';
const _user = 'user-1';
final _key = draftKey(userId: _user, boardId: _board);

Stroke _s(String id, {int? seq}) => Stroke(
  id: id,
  tool: StrokeTool.pen,
  color: const Color(0xFF1E1E24),
  width: 6,
  points: const [10, 10, 20, 20],
  seq: seq,
);

void main() {
  late FakeStrokesRepository server;
  late MemoryDraftStore drafts;
  late BoardCanvasSession session;
  var nextId = 0;

  BoardCanvasSession newSession() => BoardCanvasSession(
    boardId: _board,
    userId: _user,
    strokes: server,
    drafts: drafts,
    canvas: CanvasController(newId: () => 'n${nextId++}'),
    draftDelay: const Duration(milliseconds: 50),
  );

  /// Draws [count] dots through the controller, like a finger would.
  void draw(int count) {
    for (var i = 0; i < count; i++) {
      session.canvas
        ..strokeStart(Offset(10.0 + i, 10))
        ..strokeEnd();
    }
  }

  setUp(() {
    server = FakeStrokesRepository();
    drafts = MemoryDraftStore();
    session = newSession()..canvas.setViewportSize(const Size(270, 360));
  });
  tearDown(() => session.dispose());

  group('loading', () {
    test('fetches every page in seq order', () async {
      server.seed(_board, [for (var i = 0; i < 2500; i++) _s('s$i')]);
      await session.load();

      expect(session.loadState, CanvasLoadState.ready);
      expect(session.canvas.document.committedCount, 2500);
      expect(server.fetchCalls.map((c) => c.afterSeq), [0, 1000, 2000]);
      expect(
        server.fetchCalls.every((c) => c.limit == kStrokesPageSize),
        isTrue,
      );
      expect(session.canvas.drawingEnabled, isTrue);
    });

    test('nothing can be drawn while loading', () async {
      server.gate = Completer<void>();
      final loading = session.load();
      draw(1);
      expect(session.canvas.document.unsaved, isEmpty);
      server.gate!.complete();
      await loading;
      draw(1);
      expect(session.canvas.document.unsavedCount, 1);
    });

    test('a failure can be retried', () async {
      server.fetchFailure = BoardFailure.network;
      await session.load();
      expect(session.loadState, CanvasLoadState.failed);
      expect(session.loadFailure, BoardFailure.network);

      server.fetchFailure = null;
      await session.load();
      expect(session.loadState, CanvasLoadState.ready);
    });
  });

  group('saving', () {
    test('can keep the last strokes unsaved, and undoable', () async {
      await session.load();
      draw(8);
      expect(await session.save(keepLast: 5), isNull);
      expect(server.saved(_board), hasLength(3));
      expect(session.canvas.document.committedCount, 3);
      expect(session.canvas.document.unsavedCount, 5);
      for (var i = 0; i < 5; i++) {
        expect(session.canvas.canUndo, isTrue);
        session.canvas.undo();
      }
      expect(session.canvas.canUndo, isFalse);
      expect(await session.save(keepLast: 5), isNull);
      expect(server.saved(_board), hasLength(3));
    });

    test('strokes that are being saved cannot be undone', () async {
      await session.load();
      draw(7);
      server.gate = Completer<void>();
      final saving = session.save(keepLast: 5);
      for (var i = 0; i < 10; i++) {
        session.canvas.undo();
      }
      expect(session.canvas.document.unsavedCount, 2);
      draw(1);
      server.gate!.complete();
      expect(await saving, isNull);
      expect(server.saved(_board), hasLength(2));
      expect(session.canvas.document.unsavedCount, 1);
      expect(session.canvas.canUndo, isTrue);
    });

    test('a locked canvas takes no more strokes but still saves', () async {
      await session.load();
      draw(1);
      session.canvas
        ..strokeStart(const Offset(40, 40))
        ..strokeUpdate(const Offset(80, 80));
      session.locked = true;
      // The stroke under the finger is kept.
      expect(session.canvas.document.unsavedCount, 2);
      draw(1);
      expect(session.canvas.document.unsavedCount, 2);
      expect(await session.save(), isNull);
      expect(server.saved(_board), hasLength(2));

      session.locked = false;
      draw(1);
      expect(session.canvas.document.unsavedCount, 1);
    });

    test('moves unsaved strokes to committed, same ids, in order', () async {
      await session.load();
      draw(3);
      final ids = [for (final s in session.canvas.document.unsaved) s.id];

      expect(await session.save(), isNull);

      final committed = session.canvas.document.committed;
      expect([for (final s in committed) s.id], ids);
      expect(committed.map((s) => s.seq), [1, 2, 3]);
      expect(session.unsavedCount, 0);
      expect(server.saved(_board).map((s) => s.id), ids);
    });

    test('sends at most 300 strokes per call', () async {
      await session.load();
      draw(650);
      await session.save();
      expect(server.saveCalls.map((c) => c.length), [300, 300, 50]);
      expect(session.canvas.document.committedCount, 650);
    });

    test('a network failure keeps the strokes unsaved', () async {
      await session.load();
      draw(2);
      server.saveFailures.add(BoardFailure.network);

      expect(await session.save(), BoardFailure.network);
      expect(session.unsavedCount, 2);
      expect(session.canvas.document.committedCount, 0);
      expect(session.isSaving, isFalse);
    });

    test('a failure halfway keeps the batches that went through', () async {
      session.dispose();
      session = BoardCanvasSession(
        boardId: _board,
        userId: _user,
        strokes: _FailOnCall(server, failOn: 2),
        drafts: drafts,
        canvas: CanvasController(newId: () => 'n${nextId++}'),
      )..canvas.setViewportSize(const Size(270, 360));
      await session.load();
      draw(400);

      // The first batch of 300 goes through, the second fails.
      expect(await session.save(), BoardFailure.network);
      expect(session.canvas.document.committedCount, 300);
      expect(session.unsavedCount, 100);

      // Saving again sends the rest.
      expect(await session.save(), isNull);
      expect(session.unsavedCount, 0);
      expect(server.saved(_board).length, 400);
    });

    test('a retry after a lost response does not duplicate strokes', () async {
      await session.load();
      draw(3);
      // The server stores the strokes but the response never arrives.
      server.lostResponses.add(BoardFailure.network);

      expect(await session.save(), BoardFailure.network);
      expect(session.unsavedCount, 3);
      expect(server.saved(_board).length, 3);

      expect(await session.save(), isNull);
      // Same ids sent again; the server kept one copy and returned its seq.
      expect(server.saveCalls[0], server.saveCalls[1]);
      expect(server.saved(_board).length, 3);
      expect(
        session.canvas.document.committed.map((s) => s.seq),
        server.saved(_board).map((s) => s.seq),
      );
    });

    test('undo is off during a save, drawing is not', () async {
      await session.load();
      draw(2);
      server.gate = Completer<void>();
      final saving = session.save();
      expect(session.isSaving, isTrue);
      expect(session.canvas.canUndo, isFalse);

      draw(1);
      server.gate!.complete();
      expect(await saving, isNull);

      // The stroke drawn meanwhile is still unsaved and can be undone.
      expect(session.unsavedCount, 1);
      expect(session.canvas.canUndo, isTrue);
    });

    test('saving while a save runs waits and saves the rest', () async {
      await session.load();
      draw(2);
      server.gate = Completer<void>();
      final first = session.save();
      draw(1);
      final second = session.save();
      server.gate!.complete();
      expect(await first, isNull);
      expect(await second, isNull);
      expect(session.unsavedCount, 0);
      expect(server.saved(_board).length, 3);
    });
  });

  group('drafts', () {
    test('unsaved strokes are written to the draft after a pause', () async {
      await session.load();
      draw(2);
      expect(drafts.drafts[_key], isNull);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(drafts.drafts[_key]?.length, 2);

      session.canvas.undo();
      await session.flushDraft();
      expect(drafts.drafts[_key]?.length, 1);
    });

    test('saving clears the draft', () async {
      await session.load();
      draw(2);
      await session.flushDraft();
      await session.save();
      await pumpEventQueue();
      expect(drafts.drafts[_key], isNull);
    });

    test('a draft is restored as unsaved strokes, with the banner', () async {
      drafts.drafts[_key] = [_s('d1'), _s('d2')];
      await session.load();
      expect(session.canvas.document.unsaved.map((s) => s.id), ['d1', 'd2']);
      expect(session.showDraftBanner, isTrue);

      await session.save();
      expect(session.showDraftBanner, isFalse);
    });

    test(
      'draft strokes that were saved meanwhile are not restored twice',
      () async {
        server.seed(_board, [_s('d1')]);
        drafts.drafts[_key] = [_s('d1'), _s('d2')];
        await session.load();
        expect(session.canvas.document.committed.map((s) => s.id), ['d1']);
        expect(session.canvas.document.unsaved.map((s) => s.id), ['d2']);
        // And the draft is rewritten without it.
        await session.flushDraft();
        expect(drafts.drafts[_key]!.map((s) => s.id), ['d2']);
      },
    );

    test('drafts belong to one user', () async {
      drafts.drafts[draftKey(userId: 'someone-else', boardId: _board)] = [
        _s('theirs'),
      ];
      await session.load();
      expect(session.canvas.document.unsaved, isEmpty);
      expect(session.showDraftBanner, isFalse);
    });

    test('discarding clears the strokes and the draft', () async {
      drafts.drafts[_key] = [_s('d1')];
      await session.load();
      await session.discardUnsaved();
      expect(session.unsavedCount, 0);
      expect(drafts.drafts[_key], isNull);
      expect(session.showDraftBanner, isFalse);
    });

    test('closing the room writes a pending draft', () async {
      await session.load();
      draw(1);
      session.dispose();
      await pumpEventQueue();
      expect(drafts.drafts[_key]?.length, 1);
      // tearDown disposes again: make that a fresh session.
      session = newSession();
    });
  });

  group('FileDraftStore', () {
    late Directory dir;
    late FileDraftStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('drafts');
      store = FileDraftStore(directory: () async => dir);
    });
    tearDown(() => dir.delete(recursive: true));

    test('saves, loads and clears a draft', () async {
      expect(await store.load('k'), isEmpty);
      await store.save('k', [_s('a'), _s('b')]);
      expect(await store.load('k'), [_s('a'), _s('b')]);
      await store.clear('k');
      expect(await store.load('k'), isEmpty);
    });

    test('clears the drafts under a prefix, all but one', () async {
      for (final key in ['u/b#1', 'u/b#2', 'u/b#3', 'u/c']) {
        await store.save(key, [_s('a')]);
      }
      await store.clearOthers('u/b#', keep: 'u/b#2');
      expect(await store.load('u/b#1'), isEmpty);
      expect(await store.load('u/b#2'), hasLength(1));
      expect(await store.load('u/b#3'), isEmpty);
      expect(await store.load('u/c'), hasLength(1));
    });

    test(
      'a draft with a removed brush opens, and is saved as a plain line',
      () async {
        final key = draftKey(userId: 'user-1', boardId: _board);
        await store.save(key, [_s('a'), _s('b'), _s('c')]);
        final file = File('${dir.path}/board_drafts/$key.json');
        final json = jsonDecode(await file.readAsString()) as Map;
        final strokes = json['strokes'] as List;
        (strokes[0] as Map)['brush'] = 'brush_ribbon';
        (strokes[1] as Map)['brush'] = 'brush_stars';
        await file.writeAsString(jsonEncode(json));

        final session = BoardCanvasSession(
          boardId: _board,
          userId: 'user-1',
          strokes: server,
          drafts: store,
        );
        addTearDown(session.dispose);
        await session.load();
        expect(session.unsavedCount, 3);
        expect(await session.save(), isNull);
        expect(
          [for (final stroke in server.saved(_board)) stroke.brush],
          [null, 'brush_stars', null],
        );
        // Also waits until the store is done with its files.
        await session.flushDraft();
        await store.save(key, const []);
        expect(await store.load(key), isEmpty);
      },
    );

    test('an empty draft removes the file', () async {
      await store.save('k', [_s('a')]);
      await store.save('k', const []);
      expect(await store.load('k'), isEmpty);
    });

    test('writes in order: the last save wins', () async {
      final writes = [
        for (var i = 0; i < 10; i++)
          store.save('k', [for (var j = 0; j <= i; j++) _s('s$j')]),
      ];
      await Future.wait(writes);
      expect((await store.load('k')).length, 10);
    });

    test("clearUser removes only that user's drafts", () async {
      final mine = [
        draftKey(userId: 'user-1', boardId: 'a'),
        draftKey(userId: 'user-1', boardId: 'b'),
      ];
      final other = draftKey(userId: 'user-2', boardId: 'a');
      await store.save(mine.first, [_s('a')]);
      await store.save(other, [_s('c')]);
      // Still being written when the drafts are cleared.
      final pending = store.save(mine.last, [_s('b')]);

      await store.clearUser('user-1');
      await pending;

      expect(await store.load(mine.first), isEmpty);
      expect(await store.load(mine.last), isEmpty);
      expect(await store.load(other), [_s('c')]);
    });

    test('clearUser without any drafts does nothing', () async {
      await store.clearUser('user-1');
    });

    test('a damaged file reads as no draft', () async {
      await store.save('k', [_s('a')]);
      final file = File('${dir.path}/board_drafts/k.json');
      await file.writeAsString('{not json');
      expect(await store.load('k'), isEmpty);
      expect(await file.exists(), isFalse);
    });

    test('keys are kept to safe file names', () async {
      await store.save('../evil/key', [_s('a')]);
      expect(await store.load('../evil/key'), [_s('a')]);
      expect(
        await File('${dir.path}/board_drafts/___evil_key.json').exists(),
        isTrue,
      );
    });
  });
}

/// Delegates to [inner] but fails the [failOn]-th save call with a network
/// error before anything is stored.
class _FailOnCall implements StrokesRepository {
  _FailOnCall(this.inner, {required this.failOn});

  final FakeStrokesRepository inner;
  final int failOn;
  int _calls = 0;

  @override
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) => inner.fetchStrokes(boardId, afterSeq: afterSeq, limit: limit);

  @override
  Future<Map<String, int>> saveStrokes(String boardId, List<Stroke> strokes) {
    _calls++;
    if (_calls == failOn) {
      throw const BoardFailureException(BoardFailure.network);
    }
    return inner.saveStrokes(boardId, strokes);
  }
}
