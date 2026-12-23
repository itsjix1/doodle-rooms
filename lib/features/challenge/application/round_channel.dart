import 'dart:async';

import '../../live/application/live_diagnostics.dart';
import '../../live/data/board_channel.dart';

/// Shares a board's one live channel between the challenge and the canvas of
/// its current team round.
///
/// Messages of a round's canvas carry the round's id as "r", so strokes that
/// arrive late never end up in the next round. Messages without it are about
/// the board and go to [onBroadcast].
class ChallengeChannel {
  ChallengeChannel(this._channel);

  final BoardChannel _channel;
  final Map<String, _RoundChannel> _rounds = {};

  bool _joined = false;
  List<Map<String, dynamic>> _presences = const [];

  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    _channel.join(
      BoardChannelHandlers(
        onStatus: (joined) {
          _joined = joined;
          handlers.onStatus(joined);
          for (final round in _open) {
            round._handlers?.onStatus(joined);
          }
        },
        onBroadcast: (event, payload) {
          final roundId = payload['r'];
          if (roundId == null) {
            handlers.onBroadcast(event, payload);
          } else {
            _rounds[roundId]?._handlers?.onBroadcast(event, payload);
          }
        },
        onPresence: (presences) {
          _presences = presences;
          handlers.onPresence(presences);
          for (final round in _open) {
            round._handlers?.onPresence(presences);
          }
        },
      ),
      presence,
    );
  }

  List<_RoundChannel> get _open => _rounds.values.toList();

  Future<bool> send(String event, Map<String, dynamic> payload) =>
      _channel.send(event, payload);

  Future<void> setTracked(bool tracked) => _channel.setTracked(tracked);

  /// The part of this channel that belongs to the canvas of [roundId].
  BoardChannel round(String roundId) =>
      _rounds[roundId] = _RoundChannel(this, roundId);

  Future<void> close() {
    _rounds.clear();
    return _channel.close();
  }
}

class _RoundChannel implements BoardChannel {
  _RoundChannel(this._parent, this.roundId);

  final ChallengeChannel _parent;
  final String roundId;
  BoardChannelHandlers? _handlers;

  @override
  LiveDiagnostics? get diagnostics => _parent._channel.diagnostics;

  bool get _isOpen => identical(_parent._rounds[roundId], this);

  @override
  void join(BoardChannelHandlers handlers, Map<String, dynamic> presence) {
    _handlers = handlers;
    // The channel may have been joined long ago.
    scheduleMicrotask(() {
      if (!_isOpen || !_parent._joined) return;
      handlers
        ..onStatus(true)
        ..onPresence(_parent._presences);
    });
  }

  @override
  Future<bool> send(String event, Map<String, dynamic> payload) async =>
      _isOpen && await _parent.send(event, {...payload, 'r': roundId});

  /// Presence belongs to the board's channel.
  @override
  Future<void> setTracked(bool tracked) async {}

  @override
  Future<void> close() async {
    if (_isOpen) _parent._rounds.remove(roundId);
    _handlers = null;
  }
}
