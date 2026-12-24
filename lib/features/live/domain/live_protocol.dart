import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../canvas/domain/canvas_space.dart';
import '../../canvas/domain/save_batches.dart';
import '../../canvas/domain/stroke.dart';
import '../../canvas/domain/stroke_brush.dart';
import '../../challenge/domain/challenge.dart' show kMaxChallengeRounds;
import '../../scrapbook/domain/board_item.dart';

/// Version every live message carries as "v". Messages with another
/// version are ignored, so a newer app can change the format safely. New
/// events do not need a new version: an older app ignores events it does not
/// know, and new fields in the known ones.
const int kLiveProtocolVersion = 1;

/// What an app that sends and understands [StrokeNews] adds to its presence.
/// Apps up to 1.3.1 do not have it: while one of them is in the room,
/// finished strokes are sent in a way it understands as well.
const Map<String, dynamic> kLivePresence = {'live': 2};

/// Whether [presence] is that of an app that understands [StrokeNews].
bool readsStrokeNews(Map<String, dynamic> presence) =>
    switch (presence['live']) {
      final int live => live >= 2,
      _ => false,
    };

/// Broadcast event names on a board's channel.
abstract final class LiveEvent {
  static const String strokeBegin = 'stroke_begin';
  static const String strokePoints = 'stroke_points';
  static const String strokeEnd = 'stroke_end';
  static const String strokeRemove = 'stroke_remove';
  static const String strokesSaved = 'strokes_saved';
  static const String strokesAdd = 'strokes_add';

  /// Since 1.4.0.
  static const String strokesRequest = 'strokes_request';
  static const String syncRequest = 'sync_request';
  static const String syncResponse = 'sync_response';
  static const String cursor = 'cursor';
  static const String voteChanged = 'vote_changed';
  static const String memberRemoved = 'member_removed';
  static const String itemUpsert = 'item_upsert';
  static const String itemRemove = 'item_remove';
  static const String itemLock = 'item_lock';
  static const String itemUnlock = 'item_unlock';

  // Rounds of a challenge board. A change of votes in a round is
  // [voteChanged] with the fields of a round.
  static const String roundChanged = 'round_changed';
  static const String candidateAdded = 'candidate_added';
  static const String readyChanged = 'ready_changed';
  static const String extensionVote = 'extension_vote';
  static const String badgeGiven = 'badge_given';
  static const String drawingPresence = 'drawing_presence';
}

/// Limits on what is sent and accepted. Anything bigger is ignored.
abstract final class LiveLimits {
  /// Values (x and y each count) of one stroke still being drawn. Raw
  /// points before simplification, so more than a saved stroke may have.
  static const int maxLivePointValues = 20000;

  /// Points in one `stroke_points` message.
  static const int maxPointsPerMessage = 500;

  /// Strokes in one `strokes_add` or `sync_response` message.
  static const int maxStrokesPerMessage = 40;

  /// Compact JSON bytes of the strokes in one message.
  static const int maxStrokeBytesPerMessage = 48 * 1024;

  /// Ids in one `stroke_remove` or `strokes_saved` message.
  static const int maxIdsPerMessage = 300;

  /// Points sent along with a `stroke_begin`, and most points of the batch
  /// before that a `stroke_points` message repeats.
  static const int maxRepeatedPoints = 250;

  /// Length of a user id or request id.
  static const int maxTokenLength = 64;
}

final RegExp _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final RegExp _hexColor = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// A live message with its sender, as sent and received.
class LiveEnvelope {
  const LiveEnvelope(this.sender, this.message);

  /// User id the sender put in "u". Receivers check it against the current
  /// members; Realtime itself only lets members send at all.
  final String sender;
  final LiveMessage message;

  String get event => message.event;

  /// The broadcast payload: {"v": 1, "u": sender, ...fields}.
  Map<String, dynamic> toPayload() => {
    'v': kLiveProtocolVersion,
    'u': sender,
    ...message.fields(),
  };

  /// Parses a received broadcast. Null for an unknown event or version, or
  /// anything malformed or over the limits.
  static LiveEnvelope? decode(String event, Object? payload) {
    if (payload is! Map) return null;
    if (payload['v'] != kLiveProtocolVersion) return null;
    final sender = _token(payload['u']);
    if (sender == null) return null;
    final message = _decodeMessage(event, payload);
    return message == null ? null : LiveEnvelope(sender, message);
  }

  @override
  String toString() => 'LiveEnvelope($sender, $message)';
}

/// How a stroke looks.
typedef StrokeStyle = ({
  StrokeTool tool,
  Color color,
  double width,
  String? brush,
});

Map<String, dynamic> _styleFields(StrokeStyle style) => {
  'tool': style.tool.name,
  if (style.tool != StrokeTool.eraser) 'color': colorToHex(style.color),
  'width': style.width,
  // Versions without brushes ignore it.
  'brush': ?style.brush,
};

/// What comes with finished strokes, so that a lost, late or repeated message
/// does no harm. Apps up to 1.3.1 do not send it, and ignore it.
class StrokeNews {
  const StrokeNews({this.stamp, this.recent = const []});

  static const StrokeNews none = StrokeNews();

  /// Grows with every message of the sender about finished strokes. Of two
  /// messages about the same stroke, the one with the higher stamp counts,
  /// whichever arrives first. Null from an app up to 1.3.1.
  final int? stamp;

  /// The latest unsaved strokes the sender sent before, by id. Whoever does
  /// not have one asks for it ([StrokesRequestMessage]).
  final List<String> recent;

  Map<String, dynamic> fields() => {
    'k': ?stamp,
    // Not "r": that is the round, in a challenge (see ChallengeChannel).
    if (recent.isNotEmpty) 'have': recent,
  };
}

sealed class LiveMessage {
  const LiveMessage();

  String get event;
  Map<String, dynamic> fields();
}

/// A member started a stroke.
class StrokeBeginMessage extends LiveMessage {
  const StrokeBeginMessage({
    required this.id,
    required this.tool,
    required this.color,
    required this.width,
    this.brush,
    this.points = const [],
  });

  final String id;
  final StrokeTool tool;
  final Color color;
  final double width;

  /// Id of the brush of a pen stroke. Versions without brushes ignore it.
  final String? brush;

  /// The points so far. Apps up to 1.3.1 ignore them, and get them with the
  /// next [StrokePointsMessage].
  final List<double> points;

  StrokeStyle get style =>
      (tool: tool, color: color, width: width, brush: brush);

  @override
  String get event => LiveEvent.strokeBegin;

  @override
  Map<String, dynamic> fields() => {
    'id': id,
    ..._styleFields(style),
    if (points.isNotEmpty) 'p': points,
  };
}

/// More points of a stroke in progress: [points] are the points from
/// point [index] on (index counts points, not values). Receiving the same
/// points twice changes nothing. Every message repeats the points of the one
/// before, so that one can get lost.
class StrokePointsMessage extends LiveMessage {
  const StrokePointsMessage({
    required this.id,
    required this.index,
    required this.points,
    this.style,
  });

  final String id;
  final int index;
  final List<double> points;

  /// For those who missed the [StrokeBeginMessage]. Null from an app up to
  /// 1.3.1.
  final StrokeStyle? style;

  @override
  String get event => LiveEvent.strokePoints;

  @override
  Map<String, dynamic> fields() => {
    'id': id,
    'i': index,
    'p': points,
    if (style case final style?) ..._styleFields(style),
  };
}

/// The stroke is finished with [count] points in all, and becomes the strokes
/// [pieceIds] (more than one only when a very long line was split; the first
/// is always [id]).
///
/// [strokes] are those, as they will be saved: receivers take them, whatever
/// points they got. Without them (from an app up to 1.3.1, or because they are
/// too large for this message and follow in a [StrokesAddMessage]), receivers
/// that have all the points prepare the same strokes from them, with the
/// [paintOrder] they all have.
class StrokeEndMessage extends LiveMessage {
  StrokeEndMessage({
    required this.id,
    required this.count,
    List<String>? pieceIds,
    this.strokes,
    this.paintOrder,
    this.news = StrokeNews.none,
  }) : pieceIds = pieceIds ?? [id];

  final String id;
  final int count;
  final List<String> pieceIds;
  final List<Stroke>? strokes;

  /// Of the pieces, when [strokes] do not say it. Null from an app up to
  /// 1.3.1.
  final int? paintOrder;
  final StrokeNews news;

  @override
  String get event => LiveEvent.strokeEnd;

  @override
  Map<String, dynamic> fields() => {
    'id': id,
    'n': count,
    if (pieceIds.length != 1 || pieceIds.first != id) 'ids': pieceIds,
    if (strokes case final strokes?) 's': [for (final s in strokes) s.toJson()],
    'po': ?paintOrder,
    ...news.fields(),
  };
}

/// Unsaved strokes (finished or in progress) the sender took back: undo,
/// discard, or a cancelled stroke.
class StrokeRemoveMessage extends LiveMessage {
  const StrokeRemoveMessage(this.ids, {this.stamp});

  final List<String> ids;

  /// See [StrokeNews.stamp].
  final int? stamp;

  @override
  String get event => LiveEvent.strokeRemove;

  @override
  Map<String, dynamic> fields() => {'ids': ids, 'k': ?stamp};
}

/// The sender saved these strokes: stroke id to seq, and to the paint order the
/// server gave back. Without the latter (from an app up to 1.3.1) only the
/// server knows it.
class StrokesSavedMessage extends LiveMessage {
  const StrokesSavedMessage(this.seqById, {this.paintOrders = const {}});

  final Map<String, int> seqById;
  final Map<String, int> paintOrders;

  @override
  String get event => LiveEvent.strokesSaved;

  @override
  Map<String, dynamic> fields() => {
    's': seqById,
    if (paintOrders.isNotEmpty) 'po': paintOrders,
  };
}

/// Finished unsaved strokes of the sender, whole: after a redo, a restored
/// draft or a reconnection, when someone asked for them, and when several
/// were finished since the last message.
///
/// Without strokes it only names the latest ones ([StrokeNews.recent]), some
/// time after the last change, in case the message about that got lost. Apps
/// up to 1.3.1 ignore it then.
class StrokesAddMessage extends LiveMessage {
  const StrokesAddMessage(this.strokes, {this.news = StrokeNews.none});

  final List<Stroke> strokes;
  final StrokeNews news;

  @override
  String get event => LiveEvent.strokesAdd;

  @override
  Map<String, dynamic> fields() => {
    's': [for (final s in strokes) s.toJson()],
    ...news.fields(),
  };
}

/// The sender does not have the strokes [ids] of the member [to], who sends
/// them again: whole if they are finished (`strokes_add`), or whatever else
/// became of them. Apps up to 1.3.1 ignore this event.
class StrokesRequestMessage extends LiveMessage {
  const StrokesRequestMessage({required this.to, required this.ids});

  final String to;
  final List<String> ids;

  @override
  String get event => LiveEvent.strokesRequest;

  @override
  Map<String, dynamic> fields() => {'to': to, 'ids': ids};
}

/// The sender just joined (or came back) and asks the others for their
/// unsaved strokes.
class SyncRequestMessage extends LiveMessage {
  const SyncRequestMessage(this.requestId);

  final String requestId;

  @override
  String get event => LiveEvent.syncRequest;

  @override
  Map<String, dynamic> fields() => {'rid': requestId};
}

/// An answer to [requestId] from [to]: the sender's unsaved strokes (one
/// request may get several of these when there are many).
class SyncResponseMessage extends LiveMessage {
  const SyncResponseMessage({
    required this.requestId,
    required this.to,
    required this.strokes,
    this.news = StrokeNews.none,
  });

  final String requestId;
  final String to;
  final List<Stroke> strokes;
  final StrokeNews news;

  @override
  String get event => LiveEvent.syncResponse;

  @override
  Map<String, dynamic> fields() => {
    'rid': requestId,
    'to': to,
    's': [for (final s in strokes) s.toJson()],
    ...news.fields(),
  };
}

/// Where the sender's pen is, in logical units, while they draw. Only sent
/// when no points are that say so too: when a stroke got too long to follow it
/// live. Apps up to 1.3.1 always send it.
class CursorMessage extends LiveMessage {
  const CursorMessage(this.x, this.y);

  final double x;
  final double y;

  @override
  String get event => LiveEvent.cursor;

  @override
  Map<String, dynamic> fields() => {'x': x, 'y': y};
}

/// Finish votes or the board status changed: read them again.
class VoteChangedMessage extends LiveMessage {
  const VoteChangedMessage();

  @override
  String get event => LiveEvent.voteChanged;

  @override
  Map<String, dynamic> fields() => const {};
}

/// [memberId] is no longer on the board: an admin removed them, or they left
/// (then it is the sender).
///
/// Only a hint to read the members again: any member could send it, so
/// nobody leaves a room because of this message alone.
class MemberRemovedMessage extends LiveMessage {
  const MemberRemovedMessage(this.memberId);

  final String memberId;

  @override
  String get event => LiveEvent.memberRemoved;

  @override
  Map<String, dynamic> fields() => {'m': memberId};
}

/// About an item of a scrapbook board.
sealed class LiveItemMessage extends LiveMessage {
  const LiveItemMessage();

  String get itemId;
}

/// An item as it is now. With [moving], the sender still has their fingers on
/// it and only its position counts; otherwise it is the item's new state (new,
/// moved, edited or reordered).
class ItemUpsertMessage extends LiveItemMessage {
  const ItemUpsertMessage(this.item, {this.moving = false});

  final BoardItem item;
  final bool moving;

  @override
  String get itemId => item.id;

  @override
  String get event => LiveEvent.itemUpsert;

  @override
  Map<String, dynamic> fields() => {
    'item': item.toLiveJson(),
    if (moving) 'm': true,
  };
}

/// The sender deleted an item.
class ItemRemoveMessage extends LiveItemMessage {
  const ItemRemoveMessage(this.itemId);

  @override
  final String itemId;

  @override
  String get event => LiveEvent.itemRemove;

  @override
  Map<String, dynamic> fields() => {'id': itemId};
}

/// The sender is moving an item: nobody else can grab it until
/// [ItemUnlockMessage], or until nothing was heard of it for a few seconds.
class ItemLockMessage extends LiveItemMessage {
  const ItemLockMessage(this.itemId);

  @override
  final String itemId;

  @override
  String get event => LiveEvent.itemLock;

  @override
  Map<String, dynamic> fields() => {'id': itemId};
}

/// The sender let go of an item.
class ItemUnlockMessage extends LiveItemMessage {
  const ItemUnlockMessage(this.itemId);

  @override
  final String itemId;

  @override
  String get event => LiveEvent.itemUnlock;

  @override
  Map<String, dynamic> fields() => {'id': itemId};
}

/// What changed in a round of a challenge board.
enum RoundChange {
  /// Its phase, its settings, or there is a new round.
  round(LiveEvent.roundChanged),
  candidateAdded(LiveEvent.candidateAdded),
  votes(LiveEvent.voteChanged),
  ready(LiveEvent.readyChanged),
  extensionVote(LiveEvent.extensionVote),
  badgeGiven(LiveEvent.badgeGiven);

  const RoundChange(this.event);

  final String event;
}

/// About the rounds of a challenge board.
sealed class LiveRoundMessage extends LiveMessage {
  const LiveRoundMessage();
}

/// Round [number] of the board changed and is now at [revision].
///
/// Only a hint: whoever has an older state reads it from the server, so a
/// message that is lost, late or made up never changes what a member sees.
class RoundChangedMessage extends LiveRoundMessage {
  const RoundChangedMessage(
    this.change, {
    required this.number,
    required this.revision,
  });

  final RoundChange change;
  final int number;
  final int revision;

  @override
  String get event => change.event;

  @override
  Map<String, dynamic> fields() => {'n': number, 'rev': revision};
}

/// The sender is drawing in versus round [number]. Says nothing about what:
/// no stroke of a versus round is sent before its reveal.
class DrawingPresenceMessage extends LiveRoundMessage {
  const DrawingPresenceMessage(this.number);

  final int number;

  @override
  String get event => LiveEvent.drawingPresence;

  @override
  Map<String, dynamic> fields() => {'n': number};
}

/// Splits [strokes] into groups small enough for one message.
List<List<Stroke>> strokeMessageBatches(List<Stroke> strokes) =>
    buildSaveBatches(
      strokes,
      maxStrokes: LiveLimits.maxStrokesPerMessage,
      maxBytes: LiveLimits.maxStrokeBytesPerMessage,
    );

// --- Decoding ---------------------------------------------------------------

LiveMessage? _decodeMessage(String event, Map<dynamic, dynamic> p) {
  switch (event) {
    case LiveEvent.strokeBegin:
      final id = _objectId(p['id']);
      final style = _style(p['tool'], p['color'], p['width']);
      final points = p['p'] == null ? const <double>[] : _livePoints(p['p']);
      if (id == null || style == null || points == null) return null;
      return StrokeBeginMessage(
        id: id,
        tool: style.$1,
        color: style.$2,
        width: style.$3,
        brush: _brush(style.$1, p['brush']),
        points: points,
      );
    case LiveEvent.strokePoints:
      final id = _objectId(p['id']);
      final index = p['i'];
      final points = _livePoints(p['p']);
      if (id == null || index is! int || points == null) return null;
      if (index < 0 ||
          index * 2 + points.length > LiveLimits.maxLivePointValues) {
        return null;
      }
      StrokeStyle? style;
      if (p['tool'] != null) {
        final parsed = _style(p['tool'], p['color'], p['width']);
        if (parsed == null) return null;
        style = (
          tool: parsed.$1,
          color: parsed.$2,
          width: parsed.$3,
          brush: _brush(parsed.$1, p['brush']),
        );
      }
      return StrokePointsMessage(
        id: id,
        index: index,
        points: points,
        style: style,
      );
    case LiveEvent.strokeEnd:
      final id = _objectId(p['id']);
      final count = p['n'];
      if (id == null || count is! int) return null;
      if (count < 1 || count * 2 > LiveLimits.maxLivePointValues) return null;
      List<String>? ids;
      if (p['ids'] != null) {
        ids = _ids(p['ids']);
        if (ids == null || ids.first != id || ids.length > count) return null;
        if (ids.toSet().length != ids.length) return null;
      }
      List<Stroke>? strokes;
      if (p['s'] != null) {
        strokes = _strokes(p['s'], allowEmpty: false);
        // The very strokes it says the line became.
        if (strokes == null ||
            !listEquals([for (final s in strokes) s.id], ids ?? [id])) {
          return null;
        }
      }
      final news = _news(p);
      if (news == null) return null;
      return StrokeEndMessage(
        id: id,
        count: count,
        pieceIds: ids,
        strokes: strokes,
        paintOrder: parsePaintOrder(p['po']),
        news: news,
      );
    case LiveEvent.strokeRemove:
      final ids = _ids(p['ids']);
      final stamp = p['k'];
      if (ids == null || stamp is! int?) return null;
      return StrokeRemoveMessage(ids, stamp: stamp);
    case LiveEvent.strokesSaved:
      final raw = p['s'];
      if (raw is! Map || raw.isEmpty) return null;
      if (raw.length > LiveLimits.maxIdsPerMessage) return null;
      final seqById = <String, int>{};
      for (final entry in raw.entries) {
        final id = _objectId(entry.key);
        final seq = entry.value;
        if (id == null || seq is! int || seq < 1) return null;
        seqById[id] = seq;
      }
      // Those that make no sense are not known.
      final orders = p['po'];
      return StrokesSavedMessage(
        seqById,
        paintOrders: {
          if (orders is Map)
            for (final id in seqById.keys) id: ?parsePaintOrder(orders[id]),
        },
      );
    case LiveEvent.strokesAdd:
      final strokes = _strokes(p['s'], allowEmpty: true);
      if (strokes == null) return null;
      final news = _news(p);
      if (news == null || strokes.isEmpty && news.recent.isEmpty) return null;
      return StrokesAddMessage(strokes, news: news);
    case LiveEvent.strokesRequest:
      final to = _token(p['to']);
      final ids = _ids(p['ids']);
      if (to == null || ids == null) return null;
      return StrokesRequestMessage(to: to, ids: ids);
    case LiveEvent.syncRequest:
      final rid = _token(p['rid']);
      return rid == null ? null : SyncRequestMessage(rid);
    case LiveEvent.syncResponse:
      final rid = _token(p['rid']);
      final to = _token(p['to']);
      final strokes = _strokes(p['s'], allowEmpty: true);
      if (rid == null || to == null || strokes == null) return null;
      final news = _news(p);
      if (news == null) return null;
      return SyncResponseMessage(
        requestId: rid,
        to: to,
        strokes: strokes,
        news: news,
      );
    case LiveEvent.cursor:
      final x = p['x'];
      final y = p['y'];
      if (x is! num || y is! num) return null;
      if (!_inX(x.toDouble()) || !_inY(y.toDouble())) return null;
      return CursorMessage(x.toDouble(), y.toDouble());
    case LiveEvent.voteChanged:
      // Without a round: the votes to finish the board.
      if (p['n'] == null) return const VoteChangedMessage();
      return _roundChanged(RoundChange.votes, p);
    case LiveEvent.memberRemoved:
      final memberId = _token(p['m']);
      return memberId == null ? null : MemberRemovedMessage(memberId);
    case LiveEvent.itemUpsert:
      final item = BoardItem.tryParse(p['item']);
      final moving = p['m'] ?? false;
      if (item == null || moving is! bool) return null;
      return ItemUpsertMessage(item, moving: moving);
    case LiveEvent.itemRemove:
      final id = _objectId(p['id']);
      return id == null ? null : ItemRemoveMessage(id);
    case LiveEvent.itemLock:
      final id = _objectId(p['id']);
      return id == null ? null : ItemLockMessage(id);
    case LiveEvent.itemUnlock:
      final id = _objectId(p['id']);
      return id == null ? null : ItemUnlockMessage(id);
    case LiveEvent.roundChanged:
      return _roundChanged(RoundChange.round, p);
    case LiveEvent.candidateAdded:
      return _roundChanged(RoundChange.candidateAdded, p);
    case LiveEvent.readyChanged:
      return _roundChanged(RoundChange.ready, p);
    case LiveEvent.extensionVote:
      return _roundChanged(RoundChange.extensionVote, p);
    case LiveEvent.badgeGiven:
      return _roundChanged(RoundChange.badgeGiven, p);
    case LiveEvent.drawingPresence:
      final number = _roundNumber(p['n']);
      return number == null ? null : DrawingPresenceMessage(number);
  }
  return null;
}

/// The [StrokeNews] of a message; null when it makes no sense.
StrokeNews? _news(Map<dynamic, dynamic> p) {
  final stamp = p['k'];
  if (stamp is! int?) return null;
  final recent = p['have'] == null ? const <String>[] : _ids(p['have']);
  if (recent == null) return null;
  return StrokeNews(stamp: stamp, recent: recent);
}

RoundChangedMessage? _roundChanged(
  RoundChange change,
  Map<dynamic, dynamic> p,
) {
  final number = _roundNumber(p['n']);
  final revision = p['rev'];
  if (number == null || revision is! int || revision < 1) return null;
  return RoundChangedMessage(change, number: number, revision: revision);
}

int? _roundNumber(Object? value) =>
    value is int && value >= 1 && value <= kMaxChallengeRounds ? value : null;

String? _token(Object? value) =>
    value is String &&
        value.isNotEmpty &&
        value.length <= LiveLimits.maxTokenLength
    ? value
    : null;

String? _objectId(Object? value) =>
    value is String && _uuid.hasMatch(value) ? value : null;

List<String>? _ids(Object? value) {
  if (value is! List || value.isEmpty) return null;
  if (value.length > LiveLimits.maxIdsPerMessage) return null;
  final ids = <String>[];
  for (final item in value) {
    final id = _objectId(item);
    if (id == null) return null;
    ids.add(id);
  }
  return ids;
}

/// Tool, colour and width as the server accepts them.
(StrokeTool, Color, double)? _style(
  Object? tool,
  Object? color,
  Object? width,
) {
  final parsed = switch (tool) {
    'pen' => StrokeTool.pen,
    'marker' => StrokeTool.marker,
    'eraser' => StrokeTool.eraser,
    _ => null,
  };
  if (parsed == null) return null;
  if (width is! num) return null;
  final w = width.toDouble();
  if (!w.isFinite ||
      w < CanvasSpace.minStrokeWidth ||
      w > CanvasSpace.maxStrokeWidth) {
    return null;
  }
  Color c = const Color(0xFF000000);
  if (parsed != StrokeTool.eraser) {
    if (color is! String || !_hexColor.hasMatch(color)) return null;
    c = colorFromHex(color);
  }
  return (parsed, c, w);
}

/// Nothing but looks: a brush that makes no sense is ignored, not the stroke.
/// Whether its author unlocked it is up to the server, when it is saved.
String? _brush(StrokeTool tool, Object? value) =>
    tool == StrokeTool.pen ? parseBrushId(value) : null;

bool _inX(double x) =>
    x.isFinite &&
    x >= -CanvasSpace.margin &&
    x <= CanvasSpace.width + CanvasSpace.margin;

bool _inY(double y) =>
    y.isFinite &&
    y >= -CanvasSpace.margin &&
    y <= CanvasSpace.height + CanvasSpace.margin;

List<double>? _livePoints(Object? value) => _points(
  value,
  maxValues: LiveLimits.maxPointsPerMessage * 2,
  oneDecimal: false,
);

/// A flat [x, y, ...] list inside the canvas plus its margin, at most
/// [maxValues] values; with [oneDecimal], every value has at most one
/// decimal (as saved strokes do).
List<double>? _points(
  Object? value, {
  required int maxValues,
  required bool oneDecimal,
}) {
  if (value is! List) return null;
  if (value.length < 2 || value.length > maxValues || value.length.isOdd) {
    return null;
  }
  final points = <double>[];
  for (var i = 0; i < value.length; i++) {
    final v = value[i];
    if (v is! num) return null;
    final d = v.toDouble();
    if (!(i.isEven ? _inX(d) : _inY(d))) return null;
    if (oneDecimal && (d * 10 - (d * 10).roundToDouble()).abs() > 1e-6) {
      return null;
    }
    points.add(d);
  }
  return points;
}

/// A finished stroke as `save_strokes` accepts it. A paint order, a brush or a
/// shape that makes no sense is ignored, not the stroke.
Stroke? decodeLiveStroke(Object? value) {
  if (value is! Map) return null;
  final id = _objectId(value['id']);
  final style = _style(value['tool'], value['color'], value['width']);
  final points = _points(
    value['points'],
    maxValues: CanvasSpace.maxPointValues,
    oneDecimal: true,
  );
  if (id == null || style == null || points == null) return null;
  return Stroke(
    id: id,
    tool: style.$1,
    color: style.$2,
    width: style.$3,
    points: points,
    brush: _brush(style.$1, value['brush']),
    shape: value['shape'] == true,
    paintOrder: parsePaintOrder(value['paint_order']),
  );
}

List<Stroke>? _strokes(Object? value, {required bool allowEmpty}) {
  if (value is! List) return null;
  if (value.isEmpty && !allowEmpty) return null;
  if (value.length > LiveLimits.maxStrokesPerMessage) return null;
  final strokes = <Stroke>[];
  for (final item in value) {
    final stroke = decodeLiveStroke(item);
    if (stroke == null) return null;
    strokes.add(stroke);
  }
  return strokes;
}
