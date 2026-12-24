import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';

/// What version 1.3.1 knows of a stroke: no paint order and no shapes. Saved
/// ones are painted by seq.
Stroke strokeFor131(Stroke stroke) => Stroke.fromJson(
  stroke.toJson(includeSeq: true)
    ..remove('paint_order')
    ..remove('shape'),
);

/// The server as version 1.3.1 uses it.
class Strokes131 implements StrokesRepository {
  Strokes131(this._server);

  final StrokesRepository _server;

  @override
  Future<List<Stroke>> fetchStrokes(
    String boardId, {
    int afterSeq = 0,
    int limit = kStrokesPageSize,
  }) async => [
    for (final stroke in await _server.fetchStrokes(
      boardId,
      afterSeq: afterSeq,
      limit: limit,
    ))
      strokeFor131(stroke),
  ];

  @override
  Future<SavedStrokes> saveStrokes(String boardId, List<Stroke> strokes) async {
    final saved = await _server.saveStrokes(boardId, [
      for (final stroke in strokes) strokeFor131(stroke),
    ]);
    return (seqs: saved.seqs, paintOrders: saved.seqs);
  }
}

/// A channel on which nothing says a paint order or a shape, as version 1.3.1 sends.
class Channel131 implements BoardChannel {
  Channel131(this._channel);

  final BoardChannel _channel;

  @override
  LiveDiagnostics? get diagnostics => _channel.diagnostics;

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) =>
      _channel.join(handlers, presence);

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) =>
      _channel.send(event, {
        ...payload,
        if (payload['s'] case final List<dynamic> strokes)
          's': [
            for (final stroke in strokes)
              {...stroke as Map<String, dynamic>}
                ..remove('paint_order')
                ..remove('shape'),
          ],
      });

  @override
  Future<void> setTracked(bool tracked) => _channel.setTracked(tracked);

  @override
  Future<void> close() => _channel.close();
}
