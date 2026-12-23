import 'dart:async';
import 'dart:math' as math;

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/application/board_canvas_session.dart';
import 'package:doodle_rooms/features/live/application/board_live_session.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/application/scrapbook_session.dart';
import 'package:doodle_rooms/features/scrapbook/data/board_items_repository.dart';
import 'package:doodle_rooms/features/scrapbook/data/image_processor.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';

const _board = 'board-1';

BoardMember _member(String id, {BoardRole role = BoardRole.member}) =>
    BoardMember(
      userId: id,
      role: role,
      joinedAt: DateTime(2026),
      username: id.replaceAll('-', '_'),
      displayName: id,
      avatarColor: AppColors.pink,
    );

// user-1 is the admin.
final _members = [
  _member('user-1', role: BoardRole.admin),
  _member('user-2'),
  _member('user-3'),
];

NoteContent _note(String text) => NoteContent(text: text, color: AppColors.ink);

ItemTransform _at(double x, double y) => ItemTransform(center: Offset(x, y));

/// One member's room.
class _Peer {
  _Peer(this.canvas, this.live, this.scrapbook, this.failures);

  final BoardCanvasSession canvas;
  final BoardLiveSession live;
  final ScrapbookSession scrapbook;
  final List<BoardFailure> failures;

  List<String> get texts => [
    for (final item in scrapbook.items)
      switch (item.content) {
        NoteContent(:final text) => text,
        ImageContent() => 'photo',
      },
  ];

  Offset where(String id) =>
      scrapbook.transformOf(scrapbook.itemOf(id)!).center;

  void dispose() {
    scrapbook.dispose();
    live.dispose();
    canvas.dispose();
  }
}

void main() {
  late FakeRealtimeHub hub;
  late FakeItemsServer server;
  late FakeMediaRepository media;
  late FakeAsync time;

  _Peer open(String userId) {
    final failures = <BoardFailure>[];
    final strokes = FakeStrokesRepository();
    final canvas = BoardCanvasSession(
      boardId: _board,
      userId: userId,
      strokes: strokes,
      drafts: MemoryDraftStore(),
    )..load();
    final scrapbook = ScrapbookSession(
      boardId: _board,
      userId: userId,
      repository: server.as(userId),
      media: media,
      cache: MemoryMediaCache(),
      onFailure: failures.add,
    )..updateMembers(_members);
    final live = BoardLiveSession(
      boardId: _board,
      me: _members.firstWhere((m) => m.userId == userId),
      members: _members,
      canvasSession: canvas,
      strokes: strokes,
      channels: hub.open,
      items: scrapbook,
    );
    scrapbook
      ..attachLive(live)
      ..load();
    time.flushMicrotasks();
    return _Peer(canvas, live, scrapbook, failures);
  }

  /// Runs [body] with a fake clock.
  void run(void Function() body) => fakeAsync((async) {
    time = async;
    hub = FakeRealtimeHub();
    server = FakeItemsServer();
    media = FakeMediaRepository();
    body();
  });

  BoardItem seed(String text, {String author = 'user-1', int z = 1}) =>
      server.seed(
        _board,
        BoardItem(
          id: const Uuid().v4(),
          authorId: author,
          content: _note(text),
          transform: _at(500, 500),
          z: z,
          version: 1,
        ),
      );

  ProcessedImage photo() => ProcessedImage(
    bytes: Uint8List.fromList([1, 2, 3]),
    width: 400,
    height: 300,
  );

  group('adding', () {
    test('a note reaches the server and then the others', () {
      run(() {
        final a = open('user-1');
        final b = open('user-2');

        server.writeGate = Completer();
        a.scrapbook.addNote(_note('hello'));
        time.elapse(const Duration(milliseconds: 100));
        expect(a.texts, ['hello']);
        expect(a.scrapbook.isAdding, isTrue);
        expect(a.scrapbook.mode, ScrapbookMode.arrange);
        expect(a.scrapbook.selected, isNotNull);
        expect(b.texts, isEmpty, reason: 'not saved yet');

        server.writeGate!.complete();
        time.flushMicrotasks();
        expect(a.scrapbook.isAdding, isFalse);
        expect(b.texts, ['hello']);
        expect(server.of(_board).values.single.authorId, 'user-1');
        a.dispose();
        b.dispose();
      });
    });

    test('a photo is shown to the others only after its upload', () {
      run(() {
        final a = open('user-1');
        final b = open('user-2');

        media.uploadGate = Completer();
        a.scrapbook.addImage(photo());
        time.elapse(const Duration(milliseconds: 100));
        final item = a.scrapbook.items.single;
        final path = (item.content as ImageContent).path;
        expect(path, '$_board/${item.id}.jpg');
        expect(a.scrapbook.pendingOf(item.id)!.progress, 0.5);
        expect(a.scrapbook.pendingBytes(path), [1, 2, 3]);
        expect(hub.sentPayloads(LiveEvent.itemUpsert), isEmpty);
        expect(server.upserts, isEmpty);

        media.uploadGate!.complete();
        time.flushMicrotasks();
        expect(media.files.keys, [path]);
        expect(b.texts, ['photo']);
        a.dispose();
        b.dispose();
      });
    });

    test('a lost connection is tried again without a duplicate', () {
      run(() {
        final a = open('user-1');
        media.uploadFailures.add(BoardFailure.network);
        server.lostResponses.add(BoardFailure.network);

        a.scrapbook.addImage(photo());
        time.elapse(const Duration(minutes: 1));

        expect(media.uploads, hasLength(2));
        expect(server.upserts, hasLength(2));
        expect(server.of(_board), hasLength(1));
        expect(a.scrapbook.isAdding, isFalse);
        expect(a.failures, isEmpty);
        a.dispose();
      });
    });

    test('after a few attempts the user decides', () {
      run(() {
        final a = open('user-1');
        media.uploadFailures.addAll(List.filled(3, BoardFailure.network));
        a.scrapbook.addImage(photo());
        time.elapse(const Duration(minutes: 1));
        final id = a.scrapbook.items.single.id;
        expect(a.scrapbook.pendingOf(id)!.failure, BoardFailure.network);
        expect(a.failures, [BoardFailure.network]);

        a.scrapbook.retryAdding(id);
        time.elapse(const Duration(seconds: 1));
        expect(a.scrapbook.isAdding, isFalse);
        expect(server.of(_board).keys, [id]);

        media.uploadFailures.add(BoardFailure.invalidItem);
        a.scrapbook.addImage(photo());
        time.elapse(const Duration(seconds: 1));
        final second = a.scrapbook.selected!.id;
        a.scrapbook.discardAdding(second);
        expect(a.scrapbook.items.map((i) => i.id), [id]);
        a.dispose();
      });
    });

    test('a refused upload whose file is there after all works', () {
      run(() {
        final a = open('user-1');
        media.uploadFailures.add(BoardFailure.uploadRefused);
        a.scrapbook.addImage(photo());
        time.elapse(const Duration(seconds: 1));
        expect(server.of(_board), hasLength(1));

        // And one that is not there fails.
        server.files = {};
        media.uploadFailures.add(BoardFailure.uploadRefused);
        a.scrapbook.addImage(photo());
        time.elapse(const Duration(seconds: 1));
        expect(a.failures, [BoardFailure.uploadRefused]);
        a.dispose();
      });
    });

    test('the limits are known before anything is sent', () {
      run(() {
        for (var i = 0; i < kMaxBoardImages; i++) {
          final id = const Uuid().v4();
          server.seed(
            _board,
            BoardItem(
              id: id,
              authorId: 'user-2',
              content: ImageContent(
                path: '$_board/$id.jpg',
                width: 10,
                height: 10,
              ),
              transform: _at(1, 1),
              z: i,
              version: 1,
            ),
          );
        }
        final a = open('user-1');
        expect(a.scrapbook.addFailure(image: true), BoardFailure.imageLimit);
        expect(a.scrapbook.addFailure(image: false), isNull);
        while (server.of(_board).length < kMaxBoardItems) {
          seed('x');
        }
        a.scrapbook.load();
        time.flushMicrotasks();
        expect(a.scrapbook.addFailure(image: false), BoardFailure.itemLimit);
        a.dispose();
      });
    });

    test('a note moved while it is being added keeps its new place', () {
      run(() {
        final a = open('user-1');
        final b = open('user-2');
        server.writeGate = Completer();
        a.scrapbook.addNote(_note('hello'));
        final id = a.scrapbook.items.single.id;
        expect(a.scrapbook.grab(id), isTrue);
        a.scrapbook
          ..moveTo(_at(10, 20))
          ..release();
        server.writeGate!.complete();
        time.elapse(const Duration(seconds: 1));
        expect(server.item(_board, id)!.transform, _at(10, 20));
        expect(b.where(id), const Offset(10, 20));
        a.dispose();
        b.dispose();
      });
    });
  });

  group('moving', () {
    test('the others see it move, about 10 times a second', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        final b = open('user-2');
        hub.sent.clear();

        expect(a.scrapbook.grab(id), isTrue);
        for (var i = 1; i <= 100; i++) {
          a.scrapbook.moveTo(_at(500.0 + i, 500));
          time.elapse(const Duration(milliseconds: 10));
        }
        final moves = hub.sentPayloads(LiveEvent.itemUpsert);
        expect(moves.length, inInclusiveRange(8, 12));
        expect(moves.every((m) => m['m'] == true), isTrue);
        expect(b.where(id).dx, greaterThan(590));
        expect(server.upserts, isEmpty, reason: 'saved at the end only');

        a.scrapbook.release();
        time.flushMicrotasks();
        expect(b.where(id), const Offset(600, 500));
        expect(server.upserts, hasLength(1));
        expect(server.item(_board, id)!.version, 2);
        expect(b.scrapbook.lockedBy(id), isNull);
        a.dispose();
        b.dispose();
      });
    });

    test('nobody else can grab it meanwhile', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        final b = open('user-2');
        a.scrapbook.grab(id);
        time.flushMicrotasks();
        expect(b.scrapbook.lockedBy(id), 'user-1');
        expect(b.scrapbook.grab(id), isFalse);

        // Holding still for long keeps the lock.
        time.elapse(const Duration(seconds: 30));
        expect(b.scrapbook.grab(id), isFalse);

        a.scrapbook.release();
        time.flushMicrotasks();
        expect(b.scrapbook.grab(id), isTrue);
        a.dispose();
        b.dispose();
      });
    });

    test('a lock ends by itself when its holder goes silent', () {
      run(() {
        final id = seed('note').id;
        final b = open('user-2');
        hub
          ..receiveMessage(_board, 'user-3', ItemLockMessage(id))
          ..receiveMessage(
            _board,
            'user-3',
            ItemUpsertMessage(
              server.item(_board, id)!.copyWith(transform: _at(9, 9)),
              moving: true,
            ),
          );
        time.elapse(const Duration(seconds: 4));
        expect(b.scrapbook.lockedBy(id), 'user-3');
        expect(b.where(id), const Offset(9, 9));
        time.elapse(const Duration(seconds: 2));
        expect(b.scrapbook.lockedBy(id), isNull);
        expect(b.where(id), const Offset(500, 500), reason: 'never saved');
        b.dispose();
      });
    });

    test('a lock ends when its holder leaves the room', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        final b = open('user-2');
        a.scrapbook.grab(id);
        time.flushMicrotasks();
        expect(b.scrapbook.lockedBy(id), 'user-1');
        hub.channelOf('user-1').disconnect();
        time.flushMicrotasks();
        expect(b.scrapbook.lockedBy(id), isNull);
        a.dispose();
        b.dispose();
      });
    });

    test('two who grab at once agree on who has it', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        final b = open('user-2');
        final c = open('user-3');
        // Both before either message arrived.
        expect(b.scrapbook.grab(id), isTrue);
        expect(a.scrapbook.grab(id), isTrue);
        time.flushMicrotasks();
        expect(a.scrapbook.draggedId, id);
        expect(b.scrapbook.draggedId, isNull);
        expect(b.scrapbook.lockedBy(id), 'user-1');
        expect(c.scrapbook.lockedBy(id), 'user-1');
        // The loser's finger does nothing any more.
        b.scrapbook
          ..moveTo(_at(1, 1))
          ..release();
        time.elapse(const Duration(seconds: 1));
        expect(server.upserts, isEmpty);
        for (final p in [a, b, c]) {
          p.dispose();
        }
      });
    });

    test('someone who joins learns who holds what', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        a.scrapbook.grab(id);
        time.elapse(const Duration(milliseconds: 500));
        final b = open('user-2');
        time.flushMicrotasks();
        // At the latest when the lock is repeated.
        time.elapse(const Duration(seconds: 2));
        expect(b.scrapbook.grab(id), isFalse);
        a.dispose();
        b.dispose();
      });
    });

    test('a save waits out a lost connection', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        server.failures.addAll(List.filled(4, BoardFailure.network));
        a.scrapbook
          ..grab(id)
          ..moveTo(_at(50, 60))
          ..release();
        time.elapse(const Duration(minutes: 2));
        expect(server.item(_board, id)!.transform, _at(50, 60));
        expect(a.failures, isEmpty);
        a.dispose();
      });
    });

    test('leaving the room with an item in hand saves it', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        a.scrapbook
          ..grab(id)
          ..moveTo(_at(50, 60));
        a.dispose();
        time.elapse(const Duration(seconds: 1));
        expect(server.item(_board, id)!.transform, _at(50, 60));
      });
    });

    test('after two changes at the same time everyone sees the same', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        final b = open('user-2');
        for (final (peer, x) in [(a, 100.0), (b, 200.0)]) {
          peer.scrapbook
            ..grab(id)
            ..moveTo(_at(x, 0))
            ..release();
        }
        time.elapse(const Duration(seconds: 1));
        final stored = server.item(_board, id)!;
        expect(a.where(id), stored.transform.center);
        expect(b.where(id), stored.transform.center);
        a.dispose();
        b.dispose();
      });
    });

    test('moving again while the last move is being saved', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        server.writeGate = Completer();
        for (final x in [100.0, 200.0, 300.0]) {
          a.scrapbook
            ..grab(id)
            ..moveTo(_at(x, 0))
            ..release();
          time.elapse(const Duration(milliseconds: 100));
        }
        server.writeGate!.complete();
        time.elapse(const Duration(seconds: 1));
        expect(server.item(_board, id)!.transform, _at(300, 0));
        expect(a.where(id), const Offset(300, 0));
        a.dispose();
      });
    });
  });

  group('changing', () {
    test('order, text and deleting reach everyone', () {
      run(() {
        final first = seed('first', z: 1);
        seed('second', z: 2);
        final a = open('user-1');
        final b = open('user-2');
        expect(b.texts, ['first', 'second']);

        a.scrapbook.reorder(first.id, ItemOrder.front);
        time.flushMicrotasks();
        expect(a.texts, ['second', 'first']);
        expect(b.texts, ['second', 'first']);
        a.scrapbook.reorder(first.id, ItemOrder.back);
        time.flushMicrotasks();
        expect(b.texts, ['first', 'second']);

        a.scrapbook.editNote(first.id, _note('changed'));
        time.flushMicrotasks();
        expect(b.texts, ['changed', 'second']);

        a.scrapbook.delete(first.id);
        // So many messages at the same moment: this one waits a little.
        time.elapse(const Duration(milliseconds: 300));
        expect(a.texts, ['second']);
        expect(b.texts, ['second']);
        expect(server.of(_board).containsKey(first.id), isFalse);
        a.dispose();
        b.dispose();
      });
    });

    test('a reorder and a move being saved together both stay', () {
      run(() {
        final item = seed('first', z: 1);
        seed('second', z: 2);
        final a = open('user-1');
        server.writeGate = Completer();
        a.scrapbook.reorder(item.id, ItemOrder.front);
        a.scrapbook
          ..grab(item.id)
          ..moveTo(_at(7, 7))
          ..release();
        server.writeGate!.complete();
        time.elapse(const Duration(seconds: 1));
        final stored = server.item(_board, item.id)!;
        expect(stored.transform, _at(7, 7));
        expect(stored.z, 3);
        expect(a.scrapbook.itemOf(item.id)!.version, stored.version);
        a.dispose();
      });
    });

    test('deleting a photo deletes its file', () {
      run(() {
        final a = open('user-1');
        a.scrapbook.addImage(photo());
        time.flushMicrotasks();
        final path = media.files.keys.single;
        a.scrapbook.delete(a.scrapbook.items.single.id);
        time.flushMicrotasks();
        expect(media.deletes, [path]);
        a.dispose();
      });
    });

    test('a failed delete brings the item back', () {
      run(() {
        final id = seed('note').id;
        final a = open('user-1');
        server.failures.add(BoardFailure.network);
        a.scrapbook.delete(id);
        expect(a.texts, isEmpty);
        time.flushMicrotasks();
        expect(a.texts, ['note']);
        expect(a.failures, [BoardFailure.network]);
        a.dispose();
      });
    });

    test('members delete their own items, admins every one', () {
      run(() {
        final mine = seed('mine', author: 'user-2');
        final other = seed('other', author: 'user-3');
        final a = open('user-1');
        final b = open('user-2');
        expect(b.scrapbook.canDelete(mine), isTrue);
        expect(b.scrapbook.canDelete(other), isFalse);
        expect(b.scrapbook.canEdit(other), isFalse);
        expect(a.scrapbook.canDelete(mine), isTrue);
        expect(a.scrapbook.canEdit(mine), isFalse);
        a.dispose();
        b.dispose();
      });
    });
  });

  group('messages that cannot be trusted', () {
    test('only the author changes a text, whatever a message says', () {
      run(() {
        final item = seed('real', author: 'user-1');
        final b = open('user-2');
        hub.receiveMessage(
          _board,
          'user-3',
          ItemUpsertMessage(item.copyWith(content: _note('fake'), version: 2)),
        );
        time.flushMicrotasks();
        expect(b.texts, ['real']);
        b.dispose();
      });
    });

    test('a member cannot remove or invent the items of others', () {
      run(() {
        final item = seed('real', author: 'user-1');
        final b = open('user-2');
        hub
          ..receiveMessage(_board, 'user-3', ItemRemoveMessage(item.id))
          ..receiveMessage(
            _board,
            'user-3',
            ItemUpsertMessage(
              BoardItem(
                id: const Uuid().v4(),
                authorId: 'user-1',
                content: _note('invented'),
                transform: _at(1, 1),
                z: 9,
                version: 1,
              ),
            ),
          );
        time.flushMicrotasks();
        expect(b.texts, ['real']);
        // An admin may.
        hub.receiveMessage(_board, 'user-1', ItemRemoveMessage(item.id));
        server.of(_board).remove(item.id);
        time.flushMicrotasks();
        expect(b.texts, isEmpty);
        b.dispose();
      });
    });

    test('images of another board are ignored', () {
      run(() {
        final b = open('user-2');
        final id = const Uuid().v4();
        hub.receiveMessage(
          _board,
          'user-3',
          ItemUpsertMessage(
            BoardItem(
              id: id,
              authorId: 'user-3',
              content: ImageContent(
                path: 'other-board/$id.jpg',
                width: 5,
                height: 5,
              ),
              transform: _at(1, 1),
              z: 1,
              version: 1,
            ),
          ),
        );
        time.flushMicrotasks();
        expect(b.scrapbook.items, isEmpty);
        b.dispose();
      });
    });
  });

  group('gaps', () {
    test('a reconnect brings in everything that was missed', () {
      run(() {
        final kept = seed('kept');
        final gone = seed('gone');
        final b = open('user-2');
        hub.channelOf('user-2').disconnect();
        server.of(_board).remove(gone.id);
        server.seed(_board, kept.copyWith(transform: _at(3, 4), version: 5));
        seed('new', z: 9);
        hub.channelOf('user-2').connect();
        time.elapse(const Duration(seconds: 1));
        expect(b.texts, ['kept', 'new']);
        expect(b.where(kept.id), const Offset(3, 4));
        b.dispose();
      });
    });

    test('a skipped version asks the server', () {
      run(() {
        final item = seed('note');
        final b = open('user-2');
        final before = server.fetches;
        server.seed(
          _board,
          item.copyWith(content: _note('v3'), transform: _at(8, 8), version: 4),
        );
        // Version 3, with the new text, never arrived.
        hub.receiveMessage(
          _board,
          'user-3',
          ItemUpsertMessage(item.copyWith(transform: _at(8, 8), version: 4)),
        );
        time.flushMicrotasks();
        expect(server.fetches, before + 1);
        expect(b.texts, ['v3']);
        b.dispose();
      });
    });

    test('a message that arrives while the items load is not lost', () {
      run(() {
        server.fetchGate = Completer();
        final b = open('user-2');
        expect(b.scrapbook.loadState, ItemsLoadState.loading);
        // Saved after the snapshot was taken.
        final item = seed('late', author: 'user-3');
        hub.receiveMessage(_board, 'user-3', ItemUpsertMessage(item));
        time.flushMicrotasks();
        server.fetchGate!.complete();
        time.flushMicrotasks();
        expect(b.texts, ['late']);
        b.dispose();
      });
    });

    test('an answer older than a message does not undo it', () {
      run(() {
        final item = seed('note');
        final b = open('user-2');
        server.fetchGate = Completer();
        hub.channelOf('user-2').disconnect();
        hub.channelOf('user-2').connect();
        time.flushMicrotasks();
        hub.receiveMessage(_board, 'user-1', ItemRemoveMessage(item.id));
        final added = BoardItem(
          id: const Uuid().v4(),
          authorId: 'user-3',
          content: _note('added'),
          transform: _at(1, 1),
          z: 5,
          version: 1,
        );
        hub.receiveMessage(_board, 'user-3', ItemUpsertMessage(added));
        time.flushMicrotasks();
        server.fetchGate!.complete();
        time.flushMicrotasks();
        expect(b.texts, ['added']);
        b.dispose();
      });
    });

    test('loading fails and is retried', () {
      run(() {
        seed('note');
        server.fetchFailure = BoardFailure.network;
        final a = open('user-1');
        expect(a.scrapbook.loadState, ItemsLoadState.failed);
        server.fetchFailure = null;
        a.scrapbook.load();
        time.flushMicrotasks();
        expect(a.texts, ['note']);
        a.dispose();
      });
    });

    test('many random changes by three members end up the same', () {
      for (var round = 0; round < 20; round++) {
        run(() {
          final random = math.Random(round);
          server.latency = () => Duration(milliseconds: random.nextInt(200));
          final peers = [open('user-1'), open('user-2'), open('user-3')];
          time.elapse(const Duration(seconds: 1));
          for (var step = 0; step < 300; step++) {
            final peer = peers[random.nextInt(3)];
            final items = peer.scrapbook.items;
            final item = items.isEmpty
                ? null
                : items[random.nextInt(items.length)];
            switch (random.nextInt(8)) {
              case 0 || 1:
                peer.scrapbook.addNote(_note('n$step'));
              case 2 || 3 when item != null:
                if (peer.scrapbook.grab(item.id)) {
                  peer.scrapbook
                    ..moveTo(_at(random.nextInt(1000) + 0.0, step + 0.0))
                    ..release();
                }
              case 4 when item != null:
                peer.scrapbook.reorder(item.id, ItemOrder.values[step % 2]);
              case 5 when item != null:
                peer.scrapbook.delete(item.id);
              case 6 when item != null:
                peer.scrapbook.editNote(item.id, _note('e$step'));
              case 7:
                final channel = hub.channelOf(peer.scrapbook.userId);
                channel.joined ? channel.disconnect() : channel.connect();
            }
            if (random.nextBool()) {
              time.elapse(Duration(milliseconds: random.nextInt(50)));
            }
          }
          time.elapse(const Duration(seconds: 10));
          for (final peer in peers) {
            hub.channelOf(peer.scrapbook.userId).connect();
          }
          time.elapse(const Duration(minutes: 1));

          // Versions may run ahead of the server's until the next change.
          Map<String, String> state(Iterable<BoardItem> items) => {
            for (final i in items) i.id: '${i.toLiveJson()..remove('version')}',
          };
          final stored = state(server.of(_board).values);
          expect(stored, isNotEmpty);
          for (final peer in peers) {
            expect(
              state(peer.scrapbook.items),
              stored,
              reason: 'round $round, ${peer.scrapbook.userId}',
            );
            peer.dispose();
          }
        });
      }
    });
  });

  test('a finished board only shows its items', () {
    run(() {
      final id = seed('note').id;
      final a = open('user-1');
      a.scrapbook.grab(id);
      a.scrapbook.finish();
      time.flushMicrotasks();
      expect(a.texts, ['note']);
      expect(a.scrapbook.readOnly, isTrue);
      expect(a.scrapbook.grab(id), isFalse);
      expect(a.scrapbook.canDelete(a.scrapbook.items.single), isFalse);
      expect(a.scrapbook.addFailure(image: false), BoardFailure.boardClosed);
      a.scrapbook.setMode(ScrapbookMode.arrange);
      expect(a.scrapbook.mode, ScrapbookMode.draw);
      a.dispose();
    });
  });
}
