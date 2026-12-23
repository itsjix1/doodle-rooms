import 'dart:convert';
import 'dart:ui';

import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/live_1_3_1/live_protocol.dart' as old;

const _id = '11111111-1111-4111-8111-111111111111';
const _id2 = '22222222-2222-4222-8222-222222222222';

/// Encodes [message] like the app sends it and decodes it like a receiver
/// gets it from the wire.
LiveEnvelope? _roundTrip(LiveMessage message, {String sender = 'u-1'}) {
  final envelope = LiveEnvelope(sender, message);
  final wire = jsonDecode(jsonEncode(envelope.toPayload()));
  return LiveEnvelope.decode(envelope.event, wire);
}

Map<String, dynamic> _payload(Map<String, dynamic> fields) => {
  'v': 1,
  'u': 'u-1',
  ...fields,
};

Stroke _stroke({
  String id = _id,
  StrokeTool tool = StrokeTool.pen,
  List<double> points = const [10.5, 20, 30, 40.1],
}) => Stroke(
  id: id,
  tool: tool,
  color: const Color(0xFFF07C9B),
  width: 8,
  points: points,
);

void main() {
  group('encoding and decoding', () {
    test('every message survives the wire', () {
      final begin = _roundTrip(
        const StrokeBeginMessage(
          id: _id,
          tool: StrokeTool.marker,
          color: Color(0xFFF5B947),
          width: 28,
        ),
      )!;
      expect(begin.sender, 'u-1');
      expect(begin.message, isA<StrokeBeginMessage>());
      final b = begin.message as StrokeBeginMessage;
      expect(
        [b.id, b.tool, b.color, b.width],
        [_id, StrokeTool.marker, const Color(0xFFF5B947), 28],
      );

      final points =
          _roundTrip(
                const StrokePointsMessage(
                  id: _id,
                  index: 3,
                  points: [1, 2.5, 3, 4],
                ),
              )!.message
              as StrokePointsMessage;
      expect(points.index, 3);
      expect(points.points, [1, 2.5, 3, 4]);

      final end =
          _roundTrip(StrokeEndMessage(id: _id, count: 12))!.message
              as StrokeEndMessage;
      expect(end.count, 12);
      expect(end.pieceIds, [_id]);

      final split =
          _roundTrip(
                StrokeEndMessage(id: _id, count: 3000, pieceIds: [_id, _id2]),
              )!.message
              as StrokeEndMessage;
      expect(split.pieceIds, [_id, _id2]);

      expect(
        (_roundTrip(const StrokeRemoveMessage([_id, _id2]))!.message
                as StrokeRemoveMessage)
            .ids,
        [_id, _id2],
      );
      expect(
        (_roundTrip(const StrokesSavedMessage({_id: 5, _id2: 6}))!.message
                as StrokesSavedMessage)
            .seqById,
        {_id: 5, _id2: 6},
      );
      expect(
        (_roundTrip(StrokesAddMessage([_stroke()]))!.message
                as StrokesAddMessage)
            .strokes,
        [_stroke()],
      );
      expect(
        (_roundTrip(const SyncRequestMessage('r-1'))!.message
                as SyncRequestMessage)
            .requestId,
        'r-1',
      );
      final response =
          _roundTrip(
                SyncResponseMessage(
                  requestId: 'r-1',
                  to: 'u-2',
                  strokes: [_stroke(tool: StrokeTool.eraser)],
                ),
              )!.message
              as SyncResponseMessage;
      expect([response.requestId, response.to], ['r-1', 'u-2']);
      expect(response.strokes.single.tool, StrokeTool.eraser);
      final cursor =
          _roundTrip(const CursorMessage(100.5, 200))!.message as CursorMessage;
      expect([cursor.x, cursor.y], [100.5, 200]);
      expect(
        _roundTrip(const VoteChangedMessage())!.message,
        isA<VoteChangedMessage>(),
      );
      final removed =
          _roundTrip(const MemberRemovedMessage('u-2'))!.message
              as MemberRemovedMessage;
      expect(removed.memberId, 'u-2');
    });

    test('member_removed needs a member id', () {
      for (final member in [null, '', 7, 'x' * 65]) {
        expect(
          LiveEnvelope.decode(LiveEvent.memberRemoved, {
            'v': 1,
            'u': 'u-1',
            'm': member,
          }),
          isNull,
          reason: '$member',
        );
      }
    });

    test('payloads carry the version and sender, and stay small', () {
      final payload = const LiveEnvelope(
        'u-1',
        StrokePointsMessage(id: _id, index: 0, points: [1, 2, 3, 4]),
      ).toPayload();
      expect(payload['v'], 1);
      expect(payload['u'], 'u-1');
      expect(payload.keys, containsAll(['id', 'i', 'p']));
      // The eraser has no colour; a single piece sends no id list.
      expect(
        const StrokeBeginMessage(
          id: _id,
          tool: StrokeTool.eraser,
          color: Color(0xFF000000),
          width: 30,
        ).fields(),
        isNot(contains('color')),
      );
      expect(StrokeEndMessage(id: _id, count: 4).fields(), {'id': _id, 'n': 4});
    });

    test('big stroke lists are split into small messages', () {
      final long = [for (var i = 0; i < 4000; i++) (i % 1000).toDouble()];
      final strokes = [
        for (var i = 0; i < 30; i++)
          _stroke(id: const Uuid().v4(), points: long),
      ];
      final batches = strokeMessageBatches(strokes);
      expect(batches.length, greaterThan(1));
      expect(batches.expand((b) => b).length, 30);
      for (final batch in batches) {
        expect(
          batch.length,
          lessThanOrEqualTo(LiveLimits.maxStrokesPerMessage),
        );
        final bytes = utf8.encode(
          jsonEncode(StrokesAddMessage(batch).fields()),
        );
        // One stroke alone may pass the soft limit; batches of more never.
        if (batch.length > 1) {
          expect(
            bytes.length,
            lessThan(LiveLimits.maxStrokeBytesPerMessage + 64),
          );
        }
      }
    });
  });

  group('validation', () {
    LiveEnvelope? decode(String event, Map<String, dynamic> fields) =>
        LiveEnvelope.decode(event, _payload(fields));

    test('ignores unknown versions, events and senders', () {
      final good = {
        'id': _id,
        'i': 0,
        'p': [1, 2],
      };
      expect(decode(LiveEvent.strokePoints, good), isNotNull);
      expect(
        LiveEnvelope.decode(LiveEvent.strokePoints, {
          ...good,
          'v': 2,
          'u': 'x',
        }),
        isNull,
      );
      expect(
        LiveEnvelope.decode(LiveEvent.strokePoints, {...good, 'u': 'x'}),
        isNull,
        reason: 'no version',
      );
      expect(
        LiveEnvelope.decode(LiveEvent.strokePoints, {...good, 'v': 1}),
        isNull,
        reason: 'no sender',
      );
      expect(
        LiveEnvelope.decode(LiveEvent.strokePoints, {
          ...good,
          'v': 1,
          'u': 'x' * 65,
        }),
        isNull,
      );
      expect(decode('stroke_paint', good), isNull);
      expect(LiveEnvelope.decode(LiveEvent.strokePoints, 'text'), isNull);
    });

    test('rejects malformed strokes in progress', () {
      expect(
        decode(LiveEvent.strokeBegin, {
          'id': 'not-a-uuid',
          'tool': 'pen',
          'color': '#000000',
          'width': 4,
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokeBegin, {
          'id': _id,
          'tool': 'spray',
          'color': '#000000',
          'width': 4,
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokeBegin, {
          'id': _id,
          'tool': 'pen',
          'color': 'red',
          'width': 4,
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokeBegin, {
          'id': _id,
          'tool': 'pen',
          'color': '#000000',
          'width': 81,
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokeBegin, {
          'id': _id,
          'tool': 'eraser',
          'width': 30,
        }),
        isNotNull,
        reason: 'the eraser needs no colour',
      );

      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': 0,
          'p': [1, 2, 3],
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': -1,
          'p': [1, 2],
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': 0,
          'p': [1, 'x'],
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': 0,
          'p': [5000, 2],
        }),
        isNull,
        reason: 'outside the canvas and its margin',
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': 0,
          'p': [-40, 1480],
        }),
        isNotNull,
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': 0,
          'p': List.filled(LiveLimits.maxPointsPerMessage * 2 + 2, 1),
        }),
        isNull,
        reason: 'too many points in one message',
      );
      expect(
        decode(LiveEvent.strokePoints, {
          'id': _id,
          'i': LiveLimits.maxLivePointValues ~/ 2,
          'p': [1, 2],
        }),
        isNull,
        reason: 'past the live limit',
      );

      expect(decode(LiveEvent.strokeEnd, {'id': _id, 'n': 0}), isNull);
      expect(
        decode(LiveEvent.strokeEnd, {
          'id': _id,
          'n': 3,
          'ids': [_id2],
        }),
        isNull,
        reason: 'the first piece keeps the stroke id',
      );
      expect(
        decode(LiveEvent.strokeEnd, {
          'id': _id,
          'n': 3,
          'ids': [_id, _id],
        }),
        isNull,
      );
    });

    test('rejects finished strokes over the server limits', () {
      Map<String, dynamic> stroke(Map<String, dynamic> overrides) => {
        'id': _id,
        'tool': 'pen',
        'color': '#F07C9B',
        'width': 8,
        'points': [1, 2],
        ...overrides,
      };
      expect(
        decode(LiveEvent.strokesAdd, {
          's': [stroke({})],
        }),
        isNotNull,
      );
      expect(
        decode(LiveEvent.strokesAdd, {
          's': [
            stroke({'points': List.filled(4002, 1)}),
          ],
        }),
        isNull,
        reason: 'more than 2000 points',
      );
      expect(
        decode(LiveEvent.strokesAdd, {
          's': [
            stroke({
              'points': [1.25, 2],
            }),
          ],
        }),
        isNull,
        reason: 'two decimals',
      );
      expect(
        decode(LiveEvent.strokesAdd, {
          's': [
            stroke({'width': 0.5}),
          ],
        }),
        isNull,
      );
      expect(decode(LiveEvent.strokesAdd, {'s': []}), isNull);
      expect(
        decode(LiveEvent.strokesAdd, {
          's': List.filled(LiveLimits.maxStrokesPerMessage + 1, stroke({})),
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokesAdd, {
          's': [stroke({}), 'junk'],
        }),
        isNull,
        reason: 'one bad stroke spoils the message',
      );
      expect(
        decode(LiveEvent.syncResponse, {'rid': 'r', 'to': 'u-2', 's': []}),
        isNotNull,
      );
    });

    test('rejects malformed ids, seqs and cursors', () {
      expect(decode(LiveEvent.strokeRemove, {'ids': []}), isNull);
      expect(
        decode(LiveEvent.strokeRemove, {
          'ids': ['x'],
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokesSaved, {
          's': {_id: 0},
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokesSaved, {
          's': {_id: 1.5},
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokesSaved, {
          's': {'x': 1},
        }),
        isNull,
      );
      expect(
        decode(LiveEvent.strokesSaved, {
          's': [1],
        }),
        isNull,
      );
      expect(decode(LiveEvent.cursor, {'x': 1, 'y': 99999}), isNull);
      expect(decode(LiveEvent.cursor, {'x': 1}), isNull);
      expect(decode(LiveEvent.syncRequest, {'rid': ''}), isNull);
      expect(decode(LiveEvent.syncResponse, {'rid': 'r', 's': []}), isNull);
    });
  });

  group('the paint order', () {
    final placed = _stroke().withPaintOrder(17);

    test('comes with every finished stroke', () {
      const news = StrokeNews(stamp: 3);
      for (final message in <LiveMessage>[
        StrokeEndMessage(id: _id, count: 40, strokes: [placed], news: news),
        StrokesAddMessage([placed], news: news),
        SyncResponseMessage(requestId: 'r', to: 'u', strokes: [placed]),
      ]) {
        final strokes = switch (_roundTrip(message)!.message) {
          StrokeEndMessage(:final strokes) => strokes,
          StrokesAddMessage(:final strokes) => strokes,
          SyncResponseMessage(:final strokes) => strokes,
          _ => null,
        };
        expect(strokes, [placed], reason: message.event);
        expect(strokes!.single.paintOrder, 17);
      }
      final end =
          _roundTrip(
                StrokeEndMessage(
                  id: _id,
                  count: 40,
                  pieceIds: const [_id, _id2],
                  paintOrder: 18,
                ),
              )!.message
              as StrokeEndMessage;
      expect(end.strokes, isNull);
      expect(end.paintOrder, 18);
      final saved =
          _roundTrip(
                const StrokesSavedMessage(
                  {_id: 5, _id2: 6},
                  paintOrders: {_id: 2, _id2: 1},
                ),
              )!.message
              as StrokesSavedMessage;
      expect(saved.seqById, {_id: 5, _id2: 6});
      expect(saved.paintOrders, {_id: 2, _id2: 1});
    });

    test('is ignored when it makes no sense, but not the stroke', () {
      for (final wrong in [0, -4, 1.5, '7', true, null, 1e300, <Object>[]]) {
        final add =
            LiveEnvelope.decode(
                  LiveEvent.strokesAdd,
                  _payload({
                    's': [
                      {..._stroke().toJson(), 'paint_order': wrong},
                    ],
                  }),
                )!.message
                as StrokesAddMessage;
        expect(add.strokes, [_stroke()], reason: '$wrong');
        final saved =
            LiveEnvelope.decode(
                  LiveEvent.strokesSaved,
                  _payload({
                    's': {_id: 5, _id2: 6},
                    'po': {_id: wrong, _id2: 9, 'x': 3},
                  }),
                )!.message
                as StrokesSavedMessage;
        expect(saved.seqById, {_id: 5, _id2: 6});
        expect(saved.paintOrders, {_id2: 9});
      }
      final saved = LiveEnvelope.decode(
        LiveEvent.strokesSaved,
        _payload({
          's': {_id: 5},
          'po': [1],
        }),
      );
      expect((saved!.message as StrokesSavedMessage).paintOrders, isEmpty);
    });

    test('does not bother version 1.3.1', () {
      Object? decode(LiveMessage message) => old.LiveEnvelope.decode(
        message.event,
        jsonDecode(jsonEncode(LiveEnvelope('u-1', message).toPayload())),
      )?.message;
      expect(
        (decode(StrokesAddMessage([placed])) as old.StrokesAddMessage).strokes,
        [_stroke()],
      );
      expect(
        (decode(
          const StrokesSavedMessage({_id: 5}, paintOrders: {_id: 2}),
        ) as old.StrokesSavedMessage).seqById,
        {_id: 5},
      );
    });
  });

  group('what comes with finished strokes', () {
    const news = StrokeNews(stamp: 1700000000000, recent: [_id2]);

    test('survives the wire', () {
      final end =
          _roundTrip(
                StrokeEndMessage(
                  id: _id,
                  count: 40,
                  strokes: [_stroke()],
                  news: news,
                ),
              )!.message
              as StrokeEndMessage;
      expect(end.strokes, [_stroke()]);
      expect(end.news.stamp, news.stamp);
      expect(end.news.recent, [_id2]);

      final add =
          _roundTrip(
                const StrokesAddMessage(
                  [],
                  news: StrokeNews(stamp: 3, recent: [_id]),
                ),
              )!.message
              as StrokesAddMessage;
      expect(add.strokes, isEmpty);
      expect(add.news.recent, [_id]);

      final request =
          _roundTrip(const StrokesRequestMessage(to: 'u-2', ids: [_id, _id2]))!
                  .message
              as StrokesRequestMessage;
      expect(request.to, 'u-2');
      expect(request.ids, [_id, _id2]);

      final points =
          _roundTrip(
                const StrokePointsMessage(
                  id: _id,
                  index: 3,
                  points: [1, 2],
                  style: (
                    tool: StrokeTool.pen,
                    color: Color(0xFFF07C9B),
                    width: 8,
                    brush: 'brush_dip',
                  ),
                ),
              )!.message
              as StrokePointsMessage;
      expect(points.style!.brush, 'brush_dip');
      expect(points.style!.width, 8);
    });

    test('does not use the key of a challenge round', () {
      expect(news.fields().keys, isNot(contains('r')));
    });

    test('is checked like everything else', () {
      final stroke = _stroke().toJson();
      Map<String, dynamic> end([Map<String, dynamic> more = const {}]) =>
          _payload({
            'id': _id,
            'n': 40,
            's': [stroke],
            ...more,
          });
      LiveEnvelope? decode(Map<String, dynamic> payload) =>
          LiveEnvelope.decode(LiveEvent.strokeEnd, payload);
      expect(decode(end()), isNotNull);
      for (final (what, payload) in [
        ('another stroke', end({'id': _id2})),
        (
          'fewer strokes than ids',
          end({
            'ids': [_id, _id2],
          }),
        ),
        ('no strokes', end({'s': <Object>[]})),
        ('not strokes', end({'s': 'abc'})),
        (
          'points outside the canvas',
          end({
            's': [
              {
                ...stroke,
                'points': [1e9, 5, 5, 5],
              },
            ],
          }),
        ),
        (
          'far too many points',
          end({
            's': [
              {...stroke, 'points': List.filled(200000, 5)},
            ],
          }),
        ),
        ('a stamp that is no number', end({'k': 'x'})),
        (
          'ids that are none',
          end({
            'have': ['x'],
          }),
        ),
        ('too many ids', end({'have': List.filled(5000, _id2)})),
      ]) {
        expect(decode(payload), isNull, reason: what);
      }
      expect(
        LiveEnvelope.decode(LiveEvent.strokesAdd, _payload({'s': <Object>[]})),
        isNull,
        reason: 'nothing at all',
      );
      for (final ids in [null, <Object>[], 'x', List.filled(5000, _id)]) {
        expect(
          LiveEnvelope.decode(
            LiveEvent.strokesRequest,
            _payload({'to': 'u-2', 'ids': ids}),
          ),
          isNull,
        );
      }
    });
  });

  group('scrapbook items', () {
    final item = BoardItem(
      id: _id,
      authorId: 'u-1',
      content: const NoteContent(text: 'أهلًا', color: Color(0xFF1E1E24)),
      transform: ItemTransform(center: const Offset(10, 20), rotation: -1),
      z: 4,
      version: 3,
    );

    test('every message survives the wire', () {
      for (final moving in [true, false]) {
        final upsert =
            _roundTrip(ItemUpsertMessage(item, moving: moving))!.message
                as ItemUpsertMessage;
        expect(upsert.item.toLiveJson(), item.toLiveJson());
        expect(upsert.moving, moving);
      }
      for (final message in const [
        ItemRemoveMessage(_id),
        ItemLockMessage(_id),
        ItemUnlockMessage(_id),
      ]) {
        final decoded = _roundTrip(message)!.message as LiveItemMessage;
        expect(decoded.runtimeType, message.runtimeType);
        expect(decoded.itemId, _id);
      }
    });

    test('malformed ones are dropped', () {
      for (final (event, fields) in [
        (LiveEvent.itemUpsert, <String, dynamic>{}),
        (LiveEvent.itemUpsert, {'item': 'x'}),
        (
          LiveEvent.itemUpsert,
          {
            'item': {...item.toLiveJson(), 'x': -5},
          },
        ),
        (LiveEvent.itemUpsert, {'item': item.toLiveJson(), 'm': 'yes'}),
        (LiveEvent.itemRemove, {'id': 'nope'}),
        (LiveEvent.itemLock, <String, dynamic>{}),
        (LiveEvent.itemUnlock, {'id': 7}),
      ]) {
        expect(
          LiveEnvelope.decode(event, _payload(fields)),
          isNull,
          reason: '$event $fields',
        );
      }
    });

    test('a message from another protocol version is ignored', () {
      final payload = LiveEnvelope('u-1', ItemUpsertMessage(item)).toPayload();
      expect(
        LiveEnvelope.decode(LiveEvent.itemUpsert, {...payload, 'v': 2}),
        isNull,
      );
    });
  });

  group('rounds of a challenge', () {
    test('every message survives the wire', () {
      for (final change in RoundChange.values) {
        final message = RoundChangedMessage(change, number: 3, revision: 17);
        expect(message.event, change.event);
        final decoded = _roundTrip(message)!.message as RoundChangedMessage;
        expect(decoded.change, change);
        expect([decoded.number, decoded.revision], [3, 17]);
      }
      final presence =
          _roundTrip(const DrawingPresenceMessage(4))!.message
              as DrawingPresenceMessage;
      expect(presence.number, 4);
    });

    test('a vote for an idea is not a vote to finish the board', () {
      expect(
        _roundTrip(const VoteChangedMessage())!.message,
        isA<VoteChangedMessage>(),
      );
      expect(
        _roundTrip(
          const RoundChangedMessage(RoundChange.votes, number: 1, revision: 2),
        )!.message,
        isA<RoundChangedMessage>(),
      );
    });

    test('malformed ones are dropped', () {
      for (final (event, fields) in [
        (LiveEvent.roundChanged, <String, dynamic>{}),
        (LiveEvent.roundChanged, {'n': 1}),
        (LiveEvent.roundChanged, {'n': 0, 'rev': 1}),
        (LiveEvent.candidateAdded, {'n': '1', 'rev': 1}),
        (LiveEvent.voteChanged, {'n': 1, 'rev': -4}),
        (LiveEvent.drawingPresence, <String, dynamic>{}),
        (LiveEvent.drawingPresence, {'n': -1}),
      ]) {
        expect(
          LiveEnvelope.decode(event, _payload(fields)),
          isNull,
          reason: '$event $fields',
        );
      }
    });
  });
}
