import 'dart:async';
import 'dart:convert';

import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';

/// A message a channel sent through the hub.
typedef SentMessage = ({
  String boardId,
  String userId,
  String event,
  Map<String, dynamic> payload,
});

/// In-memory stand-in for Realtime: channels of the same board reach each
/// other, with messages JSON-encoded on the way like on the wire and
/// delivered in a microtask. Tests can also play remote members.
class FakeRealtimeHub {
  /// Channels join on their own shortly after [BoardChannel.join].
  bool autoJoin = true;

  final List<FakeBoardChannel> channels = [];
  final List<SentMessage> sent = [];

  /// Presence of members played by the test, by board id.
  final Map<String, List<Map<String, dynamic>>> remotePresence = {};

  BoardChannel open({required String boardId, required String userId}) {
    final channel = FakeBoardChannel._(this, boardId, userId);
    channels.add(channel);
    return channel;
  }

  /// The open channel of [userId] on [boardId] (the last one).
  FakeBoardChannel channelOf(String userId, {String? boardId}) =>
      channels.lastWhere(
        (c) => c.userId == userId && (boardId == null || c.boardId == boardId),
      );

  /// Messages sent with [event] (by anyone, or by [userId]).
  List<Map<String, dynamic>> sentPayloads(String event, {String? userId}) => [
    for (final m in sent)
      if (m.event == event && (userId == null || m.userId == userId)) m.payload,
  ];

  /// Delivers a message from a remote member to every joined channel of
  /// [boardId] (the payload is used as given: it may be malformed).
  void receive(String boardId, String event, Map<String, dynamic> payload) {
    _deliver(boardId, null, event, payload);
  }

  /// Delivers [message] as sent by the remote member [sender].
  void receiveMessage(String boardId, String sender, LiveMessage message) {
    final envelope = LiveEnvelope(sender, message);
    receive(boardId, envelope.event, envelope.toPayload());
  }

  /// Sets the remote members present on [boardId].
  void setRemotePresence(String boardId, List<Map<String, dynamic>> presences) {
    remotePresence[boardId] = presences;
    _syncPresence(boardId);
  }

  void _deliver(
    String boardId,
    FakeBoardChannel? from,
    String event,
    Map<String, dynamic> payload,
  ) {
    final wire = jsonEncode(payload);
    scheduleMicrotask(() {
      for (final channel in List.of(channels)) {
        if (channel == from || channel.boardId != boardId) continue;
        if (!channel.joined || channel.closed) continue;
        channel._handlers?.onBroadcast(
          event,
          jsonDecode(wire) as Map<String, dynamic>,
        );
      }
    });
  }

  void _syncPresence(String boardId) {
    final presences = [
      ...?remotePresence[boardId],
      for (final c in channels)
        if (c.boardId == boardId && c.joined && !c.closed && c.tracked)
          c._presence!,
    ];
    for (final c in channels) {
      if (c.boardId == boardId && c.joined && !c.closed) {
        c._handlers?.onPresence([
          for (final p in presences) Map<String, dynamic>.from(p),
        ]);
      }
    }
  }
}

class FakeBoardChannel implements BoardChannel {
  FakeBoardChannel._(this.hub, this.boardId, this.userId);

  final FakeRealtimeHub hub;

  @override
  LiveDiagnostics? get diagnostics => null;

  final String boardId;
  final String userId;

  BoardChannelHandlers? _handlers;
  Map<String, dynamic>? _presence;
  bool joined = false;
  bool closed = false;
  int joinCount = 0;

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    _handlers = handlers;
    _presence = presence;
    if (hub.autoJoin) scheduleMicrotask(connect);
  }

  /// The channel is joined (again).
  void connect() {
    if (closed || joined) return;
    joined = true;
    joinCount++;
    _handlers?.onStatus(true);
    hub._syncPresence(boardId);
  }

  /// The connection drops; the others see this user leave.
  void disconnect() {
    if (closed || !joined) return;
    joined = false;
    _handlers?.onStatus(false);
    hub._syncPresence(boardId);
  }

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) async {
    if (!joined || closed) return false;
    hub.sent.add((
      boardId: boardId,
      userId: userId,
      event: event,
      payload: jsonDecode(jsonEncode(payload)) as Map<String, dynamic>,
    ));
    hub._deliver(boardId, this, event, payload);
    return true;
  }

  /// False while the app is in the background.
  bool tracked = true;

  @override
  Future<void> setTracked(bool tracked) async {
    this.tracked = tracked;
    hub._syncPresence(boardId);
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    joined = false;
    hub._syncPresence(boardId);
  }
}
