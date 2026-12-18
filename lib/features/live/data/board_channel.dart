import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// What a board channel reports to its owner.
class BoardChannelHandlers {
  const BoardChannelHandlers({
    required this.onStatus,
    required this.onBroadcast,
    required this.onPresence,
  });

  /// True each time the channel is (re)joined, false when the connection
  /// is lost or the join is refused; it then keeps retrying on its own.
  final void Function(bool joined) onStatus;

  /// A broadcast from another client: the event name and its payload.
  final void Function(String event, Map<String, dynamic> payload) onBroadcast;

  /// Everyone present now, one payload per connection (a user with two
  /// devices appears twice).
  final void Function(List<Map<String, dynamic>> presences) onPresence;
}

/// The live channel of one board (the transport only; the protocol lives
/// in the live session).
abstract interface class BoardChannel {
  /// Starts joining. [presence] is tracked on every (re)join.
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence);

  /// Broadcasts [payload] as [event] to the other clients. Returns false
  /// when it could not be sent.
  Future<bool> send(String event, Map<String, dynamic> payload);

  /// Leaves the channel for good.
  Future<void> close();
}

/// Opens the channel of a board for the signed-in user.
typedef BoardChannelFactory = BoardChannel Function({
  required String boardId,
  required String userId,
});

/// Topic of a board's channel; the realtime policies parse it back.
String boardChannelTopic(String boardId) => 'board:$boardId';

/// A private Supabase Realtime channel: Realtime checks the
/// realtime.messages policies, so only members of the board can join,
/// send and track presence on it.
class SupabaseBoardChannel implements BoardChannel {
  SupabaseBoardChannel(
    this._client, {
    required this.boardId,
    required this.userId,
  });

  final SupabaseClient _client;
  final String boardId;
  final String userId;

  RealtimeChannel? _channel;
  bool _joined = false;

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    final channel = _client.channel(
      boardChannelTopic(boardId),
      opts: RealtimeChannelConfig(private: true, key: userId),
    );
    _channel = channel;
    channel
      ..onBroadcast(
        event: '*',
        callback: (message) {
          // {type: broadcast, event, payload}: the sender's payload is
          // nested.
          final event = message['event'];
          final payload = message['payload'];
          if (event is String && payload is Map) {
            handlers.onBroadcast(event, Map<String, dynamic>.from(payload));
          }
        },
      )
      ..onPresenceSync((_) {
        handlers.onPresence([
          for (final state in channel.presenceState())
            for (final presence in state.presences)
              Map<String, dynamic>.from(presence.payload),
        ]);
      })
      ..subscribe((status, error) {
        final joined = status == RealtimeSubscribeStatus.subscribed;
        _joined = joined;
        if (joined) unawaited(_track(channel, presence));
        if (status != RealtimeSubscribeStatus.closed || _channel != null) {
          handlers.onStatus(joined);
        }
      });
  }

  Future<void> _track(
    RealtimeChannel channel,
    Map<String, dynamic> presence,
  ) async {
    try {
      await channel.track(presence);
    } on Object {
      // Presence comes back with the next join.
    }
  }

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) async {
    final channel = _channel;
    // Not joined: sending would fall back to a REST call that is just as
    // likely to fail; the session resends what matters after rejoining.
    if (channel == null || !_joined) return false;
    try {
      final result = await channel.sendBroadcastMessage(
        event: event,
        payload: payload,
      );
      return result == ChannelResponse.ok;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    _joined = false;
    if (channel == null) return;
    try {
      await _client.removeChannel(channel);
    } on Object {
      // Already gone.
    }
  }
}
