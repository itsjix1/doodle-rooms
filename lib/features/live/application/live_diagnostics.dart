import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

/// Where a room's live channel is, as the transport reports it.
enum ChannelState {
  /// Not opened yet.
  idle,

  /// Asked to join, no answer yet.
  joining,
  joined,

  /// Lost or refused; joining again.
  errored,

  /// Closed by the server; opening a new channel.
  closed,

  /// Left for good.
  left,
}

/// What a room's live connection has been doing, for the hidden diagnostics
/// sheet of the room. Counts and states only: no names, no message
/// contents, no tokens.
class LiveDiagnostics extends ChangeNotifier {
  ChannelState _state = ChannelState.idle;
  ChannelState get state => _state;

  /// Times the channel was joined: the first join and every join after it.
  int _joins = 0;
  int get joins => _joins;

  /// Times a new channel was opened because the old one was closed or got
  /// stuck.
  int _reopens = 0;
  int get reopens => _reopens;

  String? _lastError;

  /// The last error the transport reported, shortened, without tokens.
  String? get lastError => _lastError;
  DateTime? _lastErrorAt;
  DateTime? get lastErrorAt => _lastErrorAt;

  final Map<String, int> _sent = {};
  final Map<String, int> _received = {};

  /// Broadcasts sent, by event.
  Map<String, int> get sent => Map.unmodifiable(_sent);

  /// Broadcasts received from others, by event.
  Map<String, int> get received => Map.unmodifiable(_received);

  /// Broadcasts that arrived in a shape the app does not read.
  int _unreadable = 0;
  int get unreadable => _unreadable;

  DateTime? _lastReceivedAt;
  DateTime? get lastReceivedAt => _lastReceivedAt;

  Set<String> _present = const {};

  /// User ids present on the channel now (shown anonymised).
  Set<String> get present => _present;

  void channelState(ChannelState state) {
    if (state == ChannelState.joined) _joins++;
    if (state == _state && state != ChannelState.joined) return;
    _state = state;
    notifyListeners();
  }

  void reopened() {
    _reopens++;
    notifyListeners();
  }

  void error(Object error) {
    _lastError = describeError(error);
    _lastErrorAt = clock.now();
    notifyListeners();
  }

  void sentEvent(String event) {
    _sent[event] = (_sent[event] ?? 0) + 1;
    notifyListeners();
  }

  void receivedEvent(String event) {
    _received[event] = (_received[event] ?? 0) + 1;
    _lastReceivedAt = clock.now();
    notifyListeners();
  }

  void unreadableMessage() {
    _unreadable++;
    notifyListeners();
  }

  void presence(Set<String> userIds) {
    if (setEquals(userIds, _present)) return;
    _present = Set.unmodifiable(userIds);
    notifyListeners();
  }

  /// An error as text that is safe to show: at most 160 characters, with
  /// anything that looks like a token (a JWT, a long key) blanked out.
  @visibleForTesting
  static String describeError(Object error) {
    var text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    text = text
        .replaceAll(
          RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'),
          '[token]',
        )
        .replaceAll(RegExp(r'[A-Za-z0-9_\-]{32,}'), '[…]');
    return text.length <= 160 ? text : '${text.substring(0, 159)}…';
  }
}

/// The diagnostics of each open room, by board id. Kept for the app's
/// life; a room drops its own when it closes (a channel still closing may
/// write to it for a moment: it is not disposed).
class LiveDiagnosticsRegistry {
  final Map<String, LiveDiagnostics> _rooms = {};

  LiveDiagnostics of(String boardId) =>
      _rooms.putIfAbsent(boardId, LiveDiagnostics.new);

  void release(String boardId) => _rooms.remove(boardId);
}
