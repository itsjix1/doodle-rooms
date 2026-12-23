import 'dart:ui';

import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/data/challenge_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_rpc.dart';

/// How strokes go to the server and come back, on boards and in rounds.
void main() {
  Stroke stroke(String id, {int? order}) => Stroke(
    id: id,
    tool: StrokeTool.pen,
    color: const Color(0xFF1E1E24),
    width: 8,
    points: const [1, 2, 3, 4],
    paintOrder: order,
  );

  late MockRpc server;
  setUp(() => server = MockRpc());

  Map<String, Future<SavedStrokes> Function(List<Stroke>)> saves() => {
    'save_strokes': (strokes) =>
        SupabaseStrokesRepository(server.client).saveStrokes('b', strokes),
    'save_round_strokes': (strokes) =>
        SupabaseChallengeRepository(server.client)
            .saveRoundStrokes('r', strokes),
  };

  test(
    'saving sends the paint order and takes the one that comes back',
    () async {
      for (final MapEntry(key: function, value: save) in saves().entries) {
        server.answer = [
          {'id': 'a', 'seq': 12, 'paint_order': 4},
          {'id': 'b', 'seq': 13, 'paint_order': 1000009},
        ];
        final saved = await save([
          stroke('a', order: 4),
          stroke('b', order: 1 << 50),
        ]);
        expect(server.calls.last.function, function);
        final sent = server.calls.last.params['p_strokes'] as List;
        expect([for (final s in sent) (s as Map)['paint_order']], [4, 1 << 50]);
        expect(saved.seqs, {'a': 12, 'b': 13});
        expect(saved.paintOrders, {'a': 4, 'b': 1000009});
      }
    },
  );

  test('a server without paint orders paints by seq', () async {
    for (final save in saves().values) {
      server.answer = [
        {'id': 'a', 'seq': 12},
      ];
      final saved = await save([stroke('a', order: 4)]);
      expect(saved.paintOrders, {'a': 12});
    }
  });

  test('fetched strokes have their paint order', () async {
    server.answer = [
      {...stroke('a', order: 7).toJson(), 'seq': 1, 'drawing_id': null},
      {...stroke('b', order: 2).toJson(), 'seq': 2, 'drawing_id': null},
    ];
    final board = await SupabaseStrokesRepository(server.client)
        .fetchStrokes('b');
    expect([for (final s in board) (s.seq, s.paintOrder)], [(1, 7), (2, 2)]);
    final round = await SupabaseChallengeRepository(server.client)
        .fetchRoundStrokes('r');
    expect([for (final s in round) s.stroke], board);
    expect([for (final s in inPaintOrder(board)) s.id], ['b', 'a']);
  });
}
