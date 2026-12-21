import 'dart:async';
import 'dart:convert';

import 'package:doodle_rooms/features/live/application/live_diagnostics.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show RealtimeSubscribeStatus;

/// A broadcast as the server relayed it.
typedef RelayedBroadcast = ({
  String topic,
  String from,
  String event,
  Map<String, dynamic> message,
});

/// Supabase Realtime as the app meets it on a phone: the client library
/// (realtime_client 2.13.2) and the server together, for private channels.
///
/// What it copies from them:
/// - `sendBroadcastMessage` adds "type" and "event" to the map it is given
///   and pushes that map; the server relays the whole map, unchanged, to the
///   other subscribers of the topic. Nothing is nested for the sender.
/// - Broadcasts never come back to their sender (self: false).
/// - Only members of the board may join (the realtime.messages policies); a
///   refused join reports `channelError` and is not tried again.
/// - A lost connection reports `channelError` on every channel, and the
///   library joins them again by itself once it is back.
/// - A channel the server closes (an expired token, for one) reports
///   `closed`, leaves the client, and never joins again.
/// - An expired token is refused until the app hands Realtime a fresh one
///   (setAuth); it is never refreshed here otherwise.
/// - Joining a topic leaves any other channel of the same client on it.
///
/// Status callbacks and messages arrive in microtasks, rejoins after
/// [rejoinAfter].
class FakeRealtimeServer {
  /// Who may join a board's channel, by board id.
  final Map<String, Set<String>> members = {};

  /// How long the library waits before joining again.
  Duration rejoinAfter = const Duration(seconds: 1);

  final Map<String, FakeRealtimeClient> _clients = {};
  final List<RelayedBroadcast> relayed = [];

  /// One device of [userId].
  FakeRealtimeClient client(String userId) =>
      _clients.putIfAbsent(userId, () => FakeRealtimeClient._(this, userId));

  /// Opens [BoardChannel]s of [userId] through [SupabaseBoardChannel], as
  /// the app does.
  BoardChannel Function({required String boardId, required String userId})
  get channels =>
      ({required boardId, required userId}) => SupabaseBoardChannel(
        client(userId),
        boardId: boardId,
        userId: userId,
        diagnostics: diagnosticsOf(userId),
      );

  final Map<String, LiveDiagnostics> _diagnostics = {};

  /// What the channels of [userId] recorded for the diagnostics sheet.
  LiveDiagnostics diagnosticsOf(String userId) =>
      _diagnostics.putIfAbsent(userId, LiveDiagnostics.new);

  /// Events relayed from [userId] (or anyone), in order.
  List<String> eventsFrom(String? userId, {String? topic}) => [
    for (final r in relayed)
      if ((userId == null || r.from == userId) &&
          (topic == null || r.topic == topic))
        r.event,
  ];

  bool _mayJoin(FakeRealtimeClient client, String topic) {
    if (!client.tokenValid || !client.online) return false;
    final boardId = topic.startsWith('board:') ? topic.substring(6) : null;
    return boardId != null &&
        (members[boardId]?.contains(client.userId) ?? false);
  }

  Iterable<FakeRealtimeLink> _joined(String topic) => [
    for (final c in _clients.values)
      for (final l in c.links)
        if (l.topic == topic && l.state == FakeLinkState.joined) l,
  ];

  void _relay(FakeRealtimeLink from, Map<String, dynamic> message) {
    final wire = jsonEncode(message);
    relayed.add((
      topic: from.topic,
      from: from.client.userId,
      event: message['event'] as String,
      message: jsonDecode(wire) as Map<String, dynamic>,
    ));
    for (final link in _joined(from.topic)) {
      if (identical(link, from)) continue;
      link._deliver(jsonDecode(wire) as Map<String, dynamic>);
    }
  }

  void _syncPresence(String topic) {
    final joined = _joined(topic).toList();
    final presences = [
      for (final l in joined)
        if (l._presence != null) l._presence!,
    ];
    for (final link in joined) {
      link._presenceSync(presences);
    }
  }
}

enum FakeLinkState { idle, joining, joined, errored, closed }

class FakeRealtimeClient implements RealtimeLinks {
  FakeRealtimeClient._(this.server, this.userId);

  final FakeRealtimeServer server;
  final String userId;
  final List<FakeRealtimeLink> links = [];

  /// The access token Realtime has is still good.
  bool tokenValid = true;

  /// The WebSocket is up.
  bool online = true;

  /// Times the app handed Realtime the session's token.
  int authRefreshes = 0;

  /// Every link this client opened, including removed ones.
  int opened = 0;

  @override
  Future<void> refreshAuth() async {
    authRefreshes++;
    tokenValid = true;
  }

  @override
  RealtimeLink open(String topic, {required String presenceKey}) {
    opened++;
    final link = FakeRealtimeLink._(this, topic);
    links.add(link);
    return link;
  }

  /// The connection drops; with [back], it comes back after that long.
  void dropConnection({Duration? back}) {
    online = false;
    for (final link in List.of(links)) {
      link._lost();
    }
    if (back != null) Timer(back, reconnect);
  }

  /// The connection is back: the library joins its channels again.
  void reconnect() {
    online = true;
    for (final link in List.of(links)) {
      if (link.state == FakeLinkState.errored) link._join();
    }
  }

  /// The token expires: the server closes every channel of this client.
  void expireToken() {
    tokenValid = false;
    for (final link in List.of(links)) {
      if (link.state == FakeLinkState.joined) link.serverClose();
    }
  }

  /// The joined channel on [topic], if any.
  FakeRealtimeLink? joinedOn(String topic) => links
      .where((l) => l.topic == topic && l.state == FakeLinkState.joined)
      .firstOrNull;
}

class FakeRealtimeLink implements RealtimeLink {
  FakeRealtimeLink._(this.client, this.topic);

  final FakeRealtimeClient client;
  final String topic;
  FakeLinkState state = FakeLinkState.idle;

  FakeRealtimeServer get _server => client.server;

  void Function(Map<String, dynamic>)? _onBroadcast;
  void Function()? _onPresence;
  void Function(RealtimeSubscribeStatus, Object?)? _status;
  Map<String, dynamic>? _presence;
  List<Map<String, dynamic>> _presences = const [];
  Timer? _rejoin;

  @override
  void onBroadcast(void Function(Map<String, dynamic> message) callback) =>
      _onBroadcast = callback;

  @override
  void onPresenceSync(void Function() callback) => _onPresence = callback;

  @override
  List<Map<String, dynamic>> presences() => [
    for (final p in _presences) Map<String, dynamic>.from(p),
  ];

  @override
  void subscribe(
    void Function(RealtimeSubscribeStatus status, Object? error) callback,
  ) {
    if (_status != null) {
      throw StateError('subscribe can only be called once per channel');
    }
    _status = callback;
    _join();
  }

  void _join() {
    if (state == FakeLinkState.closed) return;
    state = FakeLinkState.joining;
    // The library leaves any other channel of this client on the topic.
    for (final other in List.of(client.links)) {
      if (!identical(other, this) &&
          other.topic == topic &&
          (other.state == FakeLinkState.joined ||
              other.state == FakeLinkState.joining)) {
        other._leave(notify: true);
      }
    }
    scheduleMicrotask(() {
      if (state != FakeLinkState.joining) return;
      if (_server._mayJoin(client, topic)) {
        state = FakeLinkState.joined;
        _status?.call(RealtimeSubscribeStatus.subscribed, null);
        _server._syncPresence(topic);
      } else {
        // A refused join is not tried again.
        state = FakeLinkState.errored;
        _status?.call(
          RealtimeSubscribeStatus.channelError,
          Exception(
            'Unauthorized: You do not have permissions to read from '
            'this Channel topic: $topic',
          ),
        );
      }
    });
  }

  /// The connection dropped under this channel.
  void _lost() {
    if (state != FakeLinkState.joined && state != FakeLinkState.joining) {
      return;
    }
    state = FakeLinkState.errored;
    _presence = null;
    _server._syncPresence(topic);
    scheduleMicrotask(
      () => _status?.call(RealtimeSubscribeStatus.channelError, 'closed'),
    );
    _scheduleRejoin();
  }

  void _scheduleRejoin() {
    _rejoin?.cancel();
    _rejoin = Timer(_server.rejoinAfter, () {
      if (state == FakeLinkState.errored && client.online) _join();
    });
  }

  /// The server closes this channel (phx_close): it never comes back.
  void serverClose() => _leave(notify: true);

  void _leave({required bool notify}) {
    if (state == FakeLinkState.closed) return;
    final wasJoined = state == FakeLinkState.joined;
    state = FakeLinkState.closed;
    _rejoin?.cancel();
    _presence = null;
    client.links.remove(this);
    if (wasJoined) _server._syncPresence(topic);
    if (notify) {
      scheduleMicrotask(
        () => _status?.call(RealtimeSubscribeStatus.closed, null),
      );
    }
  }

  @override
  Future<void> track(Map<String, dynamic> presence) async {
    if (state != FakeLinkState.joined) return;
    _presence = jsonDecode(jsonEncode(presence)) as Map<String, dynamic>;
    _server._syncPresence(topic);
  }

  @override
  Future<void> untrack() async {
    if (state != FakeLinkState.joined) return;
    _presence = null;
    _server._syncPresence(topic);
  }

  @override
  Future<bool> broadcast(String event, Map<String, dynamic> payload) async {
    if (state != FakeLinkState.joined) return false;
    // What sendBroadcastMessage does to the map it is given.
    payload['type'] = 'broadcast';
    payload['event'] = event;
    _server._relay(this, payload);
    return true;
  }

  @override
  Future<void> remove() async => _leave(notify: true);

  void _deliver(Map<String, dynamic> message) {
    scheduleMicrotask(() {
      if (state == FakeLinkState.joined) _onBroadcast?.call(message);
    });
  }

  void _presenceSync(List<Map<String, dynamic>> presences) {
    _presences = [
      for (final p in presences)
        jsonDecode(jsonEncode(p)) as Map<String, dynamic>,
    ];
    scheduleMicrotask(() => _onPresence?.call());
  }
}
