import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/live_diagnostics.dart';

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
  /// Where what happens on the channel is noted; null when nowhere.
  LiveDiagnostics? get diagnostics;

  /// Starts joining. [presence] is tracked on every (re)join.
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence);

  /// Broadcasts [payload] as [event] to the other clients. Returns false
  /// when it could not be sent.
  Future<bool> send(String event, Map<String, dynamic> payload);

  /// With false, this user stops being present (the app went to the
  /// background) while the channel stays joined; true makes them present
  /// again.
  Future<void> setTracked(bool tracked);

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

/// One Realtime channel as [SupabaseBoardChannel] uses it: the Supabase
/// client in the app ([SupabaseRealtimeLinks]), and in tests a fake that
/// behaves like the client and the server together.
abstract interface class RealtimeLink {
  /// [callback] gets each broadcast as the client hands it over.
  void onBroadcast(void Function(Map<String, dynamic> message) callback);

  void onPresenceSync(void Function() callback);

  /// Everyone present now, one payload per connection.
  List<Map<String, dynamic>> presences();

  /// Joins. [callback] gets every status change from then on.
  void subscribe(
    void Function(RealtimeSubscribeStatus status, Object? error) callback,
  );

  Future<void> track(Map<String, dynamic> presence);

  Future<void> untrack();

  /// Sends a broadcast. True when it went out.
  Future<bool> broadcast(String event, Map<String, dynamic> payload);

  /// Leaves for good.
  Future<void> remove();
}

/// Opens [RealtimeLink]s.
abstract interface class RealtimeLinks {
  /// Hands Realtime the signed-in session's access token now, so a join
  /// is checked against the user and not a token that expired meanwhile.
  Future<void> refreshAuth();

  /// A private channel on [topic]; [presenceKey] keys this connection's
  /// presence.
  RealtimeLink open(String topic, {required String presenceKey});
}

/// [RealtimeLinks] on the app's Supabase client.
class SupabaseRealtimeLinks implements RealtimeLinks {
  SupabaseRealtimeLinks(this._client);

  final SupabaseClient _client;

  @override
  Future<void> refreshAuth() async {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null) return;
    try {
      await _client.realtime.setAuth(token);
    } on FormatException {
      // An expired token: auth refreshes it and hands it over itself.
    }
  }

  @override
  RealtimeLink open(String topic, {required String presenceKey}) =>
      _SupabaseRealtimeLink(
        _client,
        _client.channel(
          topic,
          opts: RealtimeChannelConfig(private: true, key: presenceKey),
        ),
      );
}

class _SupabaseRealtimeLink implements RealtimeLink {
  _SupabaseRealtimeLink(this._client, this._channel);

  final SupabaseClient _client;
  final RealtimeChannel _channel;

  @override
  void onBroadcast(void Function(Map<String, dynamic> message) callback) =>
      _channel.onBroadcast(event: '*', callback: callback);

  @override
  void onPresenceSync(void Function() callback) =>
      _channel.onPresenceSync((_) => callback());

  @override
  List<Map<String, dynamic>> presences() => [
    for (final state in _channel.presenceState())
      for (final presence in state.presences)
        Map<String, dynamic>.from(presence.payload),
  ];

  @override
  void subscribe(
    void Function(RealtimeSubscribeStatus status, Object? error) callback,
  ) => _channel.subscribe(callback);

  @override
  Future<void> track(Map<String, dynamic> presence) => _channel.track(presence);

  @override
  Future<void> untrack() => _channel.untrack();

  @override
  Future<bool> broadcast(String event, Map<String, dynamic> payload) async =>
      await _channel.sendBroadcastMessage(event: event, payload: payload) ==
      ChannelResponse.ok;

  @override
  Future<void> remove() => _client.removeChannel(_channel);
}

/// A private Supabase Realtime channel: Realtime checks the
/// realtime.messages policies, so only members of the board can join,
/// send and track presence on it.
///
/// On the wire, a broadcast is `{"type": "broadcast", "event": ...,
/// "payload": {...the live message...}}`. Realtime relays the map it gets
/// as it is, and the client adds only "type" and "event", so the live
/// message is put under "payload" here. Apps up to 1.3.0 sent the live
/// message without it; those still arrive and are read too.
///
/// It stays joined by itself:
/// - Before every join the session's token is handed to Realtime
///   ([RealtimeLinks.refreshAuth]), so a join never uses an expired one.
/// - After a lost connection the client joins again on its own. If that
///   has not worked after [stuckAfter] (a refused join is never tried
///   again by the client), a new channel is opened.
/// - A channel the server closes (an expired token, for one) never comes
///   back by itself: a new one is opened after [retryDelays]. That is also
///   what happens when the project sends too many messages a second, and then
///   to everybody at once: so nobody comes back at exactly the same moment,
///   and the wait only starts over at the shortest one after the channel has
///   stayed joined for [stableAfter].
class SupabaseBoardChannel implements BoardChannel {
  SupabaseBoardChannel(
    this._links, {
    required this.boardId,
    required this.userId,
    this.diagnostics,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
    this.stuckAfter = const Duration(seconds: 15),
    this.stableAfter = const Duration(seconds: 30),
    math.Random? random,
  }) : _random = random ?? math.Random();

  final RealtimeLinks _links;
  final String boardId;
  final String userId;
  @override
  final LiveDiagnostics? diagnostics;

  /// Waits before opening a new channel, one more each time in a row; the
  /// last one repeats.
  final List<Duration> retryDelays;

  /// How long the channel may stay lost or refused before a new one is
  /// opened.
  final Duration stuckAfter;

  /// How long the channel has to stay joined to count as working again.
  final Duration stableAfter;

  final math.Random _random;

  BoardChannelHandlers? _handlers;
  Map<String, dynamic> _presence = const {};
  RealtimeLink? _link;
  bool _joined = false;
  DateTime? _joinedAt;
  bool _tracked = true;

  /// What [BoardChannelHandlers.onStatus] was last told; null before.
  bool? _reported;
  bool _closed = false;
  int _attempt = 0;
  int _generation = 0;
  Timer? _retry;

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    _handlers = handlers;
    _presence = presence;
    unawaited(_open());
  }

  Future<void> _open() async {
    final generation = ++_generation;
    diagnostics?.channelState(ChannelState.joining);
    try {
      await _links.refreshAuth();
    } on Object catch (error) {
      diagnostics?.error(error);
    }
    if (_closed || generation != _generation) return;
    final link = _links.open(boardChannelTopic(boardId), presenceKey: userId);
    _link = link;
    link
      ..onBroadcast((message) {
        if (identical(link, _link)) _onMessage(message);
      })
      ..onPresenceSync(() {
        if (!identical(link, _link)) return;
        final presences = link.presences();
        diagnostics?.presence({
          for (final p in presences)
            if (p['user_id'] case final String id) id,
        });
        _handlers?.onPresence(presences);
      })
      ..subscribe((status, error) => _onStatus(link, status, error));
    // Also when the first join never answers.
    _watch();
  }

  void _onStatus(
    RealtimeLink link,
    RealtimeSubscribeStatus status,
    Object? error,
  ) {
    if (_closed || !identical(link, _link)) return;
    if (error != null) diagnostics?.error(error);
    switch (status) {
      case RealtimeSubscribeStatus.subscribed:
        _joined = true;
        _joinedAt = clock.now();
        _retry?.cancel();
        diagnostics?.channelState(ChannelState.joined);
        if (_tracked) unawaited(_track(link));
        // Every join: the session catches up on what it missed.
        _report(true, force: true);
      case RealtimeSubscribeStatus.channelError ||
          RealtimeSubscribeStatus.timedOut:
        _lost();
        diagnostics?.channelState(ChannelState.errored);
        if (error == null) {
          diagnostics?.error(status.name);
        }
        _report(false);
        // The client may join again by itself; if not, open a new one.
        _watch();
      case RealtimeSubscribeStatus.closed:
        _lost();
        diagnostics?.channelState(ChannelState.closed);
        _report(false);
        final delay = _nextDelay();
        _reopenLater(delay + delay * (_random.nextDouble() / 2));
    }
  }

  void _lost() {
    _joined = false;
    final since = _joinedAt;
    _joinedAt = null;
    if (since != null && clock.now().difference(since) >= stableAfter) {
      _attempt = 0;
    }
  }

  void _report(bool joined, {bool force = false}) {
    if (!force && _reported == joined) return;
    _reported = joined;
    _handlers?.onStatus(joined);
  }

  /// Opens a new channel if this one is not joined after [stuckAfter].
  void _watch() {
    if (_retry?.isActive ?? false) return;
    final delay = _nextDelay();
    _reopenLater(delay > stuckAfter ? delay : stuckAfter, count: false);
  }

  Duration _nextDelay() =>
      retryDelays[_attempt.clamp(0, retryDelays.length - 1)];

  void _reopenLater(Duration delay, {bool count = true}) {
    _retry?.cancel();
    if (count) _attempt++;
    _retry = Timer(delay, () {
      if (_closed || _joined) return;
      if (!count) _attempt++;
      unawaited(_reopen());
    });
  }

  Future<void> _reopen() async {
    final old = _link;
    _link = null;
    diagnostics?.reopened();
    if (old != null) {
      try {
        // Left first: the client would leave it anyway when the new one
        // joins the same topic.
        await old.remove();
      } on Object {
        // Already gone.
      }
    }
    if (_closed) return;
    await _open();
  }

  void _onMessage(Map<String, dynamic> message) {
    final event = message['event'];
    final nested = message['payload'];
    final Map<String, dynamic> payload;
    if (event is! String) {
      diagnostics?.unreadableMessage();
      return;
    }
    if (nested is Map) {
      payload = Map<String, dynamic>.from(nested);
    } else if (message.containsKey('v')) {
      // From an app up to 1.3.0: the live message itself, with the keys
      // the client added.
      payload = Map<String, dynamic>.from(message)
        ..remove('type')
        ..remove('event');
    } else {
      diagnostics?.unreadableMessage();
      return;
    }
    diagnostics?.receivedEvent(event);
    _handlers?.onBroadcast(event, payload);
  }

  Future<void> _track(RealtimeLink link) async {
    try {
      await link.track(_presence);
    } on Object catch (error) {
      // Presence comes back with the next join.
      diagnostics?.error(error);
    }
  }

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) async {
    final link = _link;
    // Not joined: sending would fall back to a REST call that is just as
    // likely to fail; the session resends what matters after rejoining.
    if (link == null || !_joined) return false;
    try {
      final sent = await link.broadcast(event, {'payload': payload});
      if (sent) diagnostics?.sentEvent(event);
      return sent;
    } on Object catch (error) {
      diagnostics?.error(error);
      return false;
    }
  }

  @override
  Future<void> setTracked(bool tracked) async {
    if (tracked == _tracked) return;
    _tracked = tracked;
    final link = _link;
    if (link == null || !_joined) return;
    if (tracked) {
      await _track(link);
    } else {
      try {
        await link.untrack();
      } on Object catch (error) {
        diagnostics?.error(error);
      }
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _generation++;
    _retry?.cancel();
    final link = _link;
    _link = null;
    _joined = false;
    diagnostics?.channelState(ChannelState.left);
    if (link == null) return;
    try {
      await link.remove();
    } on Object {
      // Already gone.
    }
  }
}
