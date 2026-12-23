import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:clock/clock.dart';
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

/// How messages travel from the server to each device: some are lost, late,
/// there twice, or overtaken by later ones. The same seed always gives the
/// same trouble.
class FakeNetwork {
  FakeNetwork(
    int seed, {
    this.loss = 0,
    this.repeat = 0,
    this.minDelay = Duration.zero,
    this.maxDelay = Duration.zero,
  }) : _random = math.Random(seed);

  final math.Random _random;

  /// Share of the messages that never arrive, and of those that come twice.
  double loss;
  double repeat;

  /// Every message takes its own time in between: some overtake others.
  Duration minDelay;
  Duration maxDelay;

  /// When set, the only messages that get lost are those it says yes to.
  bool Function(String from, String event, Map<String, dynamic> message)? drops;

  /// The delays of the copies of a message that arrive.
  List<Duration> _copies(
    String from,
    String event,
    Map<String, dynamic> message,
  ) {
    final lost =
        drops?.call(from, event, message) ?? _random.nextDouble() < loss;
    if (lost) return const [];
    final copies = _random.nextDouble() < repeat ? 2 : 1;
    final spread = (maxDelay - minDelay).inMicroseconds;
    return [
      for (var i = 0; i < copies; i++)
        minDelay +
            Duration(microseconds: spread <= 0 ? 0 : _random.nextInt(spread)),
    ];
  }
}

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
/// - A project over its messages per second ([messageLimit]) is cut off: every
///   channel gets a "system" error, which the library reports as
///   `channelError`, and is closed.
///
/// Status callbacks and messages arrive in microtasks (messages later or
/// never with a [network]), rejoins after [rejoinAfter].
class FakeRealtimeServer {
  /// Who may join a board's channel, by board id.
  final Map<String, Set<String>> members = {};

  /// How long the library waits before joining again.
  Duration rejoinAfter = const Duration(seconds: 1);

  /// What happens to messages on their way; null when all arrive at once.
  FakeNetwork? network;

  /// Most messages a second, sent and delivered ones together, as Realtime
  /// counts them; null for no limit.
  int? messageLimit;

  /// Times the project went over [messageLimit].
  int cutOffs = 0;

  /// Each broadcast: when, by whom, and how many messages it counts as (one
  /// sent, and one for every device it is delivered to).
  final List<({DateTime at, String from, String event, int count})> traffic =
      [];

  /// Messages counted from [start] on, for [time].
  int countedIn(DateTime start, Duration time) {
    final end = start.add(time);
    var count = 0;
    for (final t in traffic) {
      if (!t.at.isBefore(start) && t.at.isBefore(end)) count += t.count;
    }
    return count;
  }

  /// The most messages counted in any second between [start] and [end].
  int busiestSecond([DateTime? start, DateTime? end]) {
    var most = 0;
    var sum = 0;
    var first = 0;
    for (var i = 0; i < traffic.length; i++) {
      final t = traffic[i];
      sum += t.count;
      while (t.at.difference(traffic[first].at) >= const Duration(seconds: 1)) {
        sum -= traffic[first++].count;
      }
      if (start != null && traffic[first].at.isBefore(start)) continue;
      if (end != null && t.at.isAfter(end)) break;
      most = math.max(most, sum);
    }
    return most;
  }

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
        random: math.Random(userId.hashCode),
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
    final others = [
      for (final link in _joined(from.topic))
        if (!identical(link, from)) link,
    ];
    traffic.add((
      at: clock.now(),
      from: from.client.userId,
      event: message['event'] as String,
      count: 1 + others.length,
    ));
    for (final link in others) {
      Map<String, dynamic> copy() => jsonDecode(wire) as Map<String, dynamic>;
      final network = this.network;
      if (network == null) {
        link._deliver(copy());
        continue;
      }
      for (final delay in network._copies(
        from.client.userId,
        message['event'] as String,
        message,
      )) {
        Timer(delay, () => link._deliver(copy()));
      }
    }
    _checkLimit();
  }

  void _checkLimit() {
    final limit = messageLimit;
    if (limit == null) return;
    final since = clock.now().subtract(const Duration(seconds: 1));
    var count = 0;
    for (final t in traffic.reversed) {
      if (!t.at.isAfter(since) || !t.at.isAfter(_lastCutOff)) break;
      count += t.count;
    }
    if (count > limit) cutOff();
  }

  DateTime _lastCutOff = DateTime(0);

  /// Too many messages: everybody is disconnected.
  void cutOff() {
    cutOffs++;
    _lastCutOff = clock.now();
    for (final client in _clients.values) {
      for (final link in List.of(client.links)) {
        if (link.state != FakeLinkState.joined) continue;
        link._systemError('Too many messages per second');
        link.serverClose();
      }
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

  /// A "system" message about an error: the library passes it on as an error
  /// of the channel.
  void _systemError(String text) => scheduleMicrotask(
    () => _status?.call(RealtimeSubscribeStatus.channelError, Exception(text)),
  );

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
