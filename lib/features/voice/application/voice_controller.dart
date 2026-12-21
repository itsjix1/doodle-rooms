import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

import '../data/mic_permission.dart';
import '../data/voice_room.dart';
import '../data/voice_token_repository.dart';
import '../domain/voice_failure.dart';

enum VoiceStatus {
  /// Not in voice.
  idle,
  connecting,
  connected,

  /// Connection lost; getting it back.
  reconnecting,

  /// Left automatically after the app stayed in the background too long.
  droppedInBackground,

  /// Could not join, or lost the connection for good ([VoiceController.failure]).
  failed,
}

/// Outcome of turning the microphone on.
enum MicToggleResult { done, permissionDenied, permissionPermanentlyDenied }

/// Voice chat of one board room: joining and leaving, the microphone, the
/// speaker (deafen), and each member's local volume and mute.
///
/// Joining fetches a fresh token every time (also when rejoining after a
/// lost connection), so an expired token never blocks a reconnect. While
/// connected, LiveKit refreshes the session's token by itself.
///
/// In the background, voice stays on for [backgroundGrace] so a quick
/// switch to another app does not drop it, with the microphone muted (the
/// system would cut it off anyway, and the user is not looking). After
/// that it disconnects, and [VoiceStatus.droppedInBackground] offers to
/// rejoin.
class VoiceController extends ChangeNotifier {
  VoiceController({
    required this.boardId,
    required this._tokens,
    required this._createRoom,
    required this._micPermission,
    DateTime Function()? clock,
    this.backgroundGrace = const Duration(seconds: 60),
    this.retryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ],
  }) : _clock = clock ?? DateTime.now;

  final String boardId;
  final VoiceTokenRepository _tokens;
  final VoiceRoomFactory _createRoom;
  final MicPermission _micPermission;
  final DateTime Function() _clock;

  /// How long voice survives in the background.
  final Duration backgroundGrace;

  /// Waits before each attempt to join again after the room gave up
  /// reconnecting.
  final List<Duration> retryDelays;

  VoiceRoom? _room;
  StreamSubscription<VoiceRoomEvent>? _roomEvents;
  bool _disposed = false;

  /// Bumped on every join and leave, so a slow join that was abandoned
  /// does not take over.
  int _generation = 0;

  VoiceStatus _status = VoiceStatus.idle;
  VoiceStatus get status => _status;

  VoiceFailure? _failure;

  int _reconnects = 0;

  /// Times the connection dropped and the voice service tried to get it
  /// back (for diagnostics).
  int get reconnects => _reconnects;

  String? _lastDisconnect;

  /// Why the voice service last dropped this device, in its words (for
  /// diagnostics); null when it never did.
  String? get lastDisconnect => _lastDisconnect;

  /// Why the last join failed or the connection was lost; null otherwise.
  VoiceFailure? get failure => _failure;

  bool get isInVoice =>
      _status == VoiceStatus.connected || _status == VoiceStatus.reconnecting;

  bool _micOn = false;
  bool get micOn => _micOn;

  bool _deafened = false;

  /// All incoming voices are muted on this device.
  bool get deafened => _deafened;

  List<VoiceParticipantInfo> _participants = const [];

  /// Everyone in voice, this device first. Empty when not in voice.
  List<VoiceParticipantInfo> get participants => _participants;

  /// User ids of who is speaking now.
  Set<String> get speakingIds => {
    for (final p in _participants)
      if (p.isSpeaking) p.id,
  };

  final Map<String, double> _volumes = {};
  final Set<String> _muted = {};

  /// Chosen volume of a member, 0 to 1 (full by default).
  double volumeOf(String id) => _volumes[id] ?? 1;

  /// Muted locally (by this user, for themselves only).
  bool isMuted(String id) => _muted.contains(id);

  DateTime? _backgroundSince;
  Timer? _backgroundTimer;
  bool _micBeforeBackground = false;
  Timer? _retryTimer;
  int _retryAttempt = 0;

  void _set(VoiceStatus status, {VoiceFailure? failure}) {
    _status = status;
    _failure = failure;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // --- Joining and leaving ------------------------------------------------

  /// Joins voice with the microphone off. Also rejoins after a failure or
  /// after being dropped in the background.
  Future<void> join() async {
    if (_disposed || _status == VoiceStatus.connecting || isInVoice) return;
    _retryTimer?.cancel();
    _retryAttempt = 0;
    _set(VoiceStatus.connecting);
    await _connect(reconnecting: false);
  }

  /// Fetches a token and connects a new room. False when it failed.
  Future<bool> _connect({required bool reconnecting}) async {
    final generation = ++_generation;
    await _closeRoom();
    _micOn = false;
    try {
      final credentials = await _tokens.fetchToken(boardId);
      if (generation != _generation || _disposed) return false;
      final room = _createRoom();
      _room = room;
      _roomEvents = room.events.listen(_onRoomEvent);
      await room.connect(credentials.url, credentials.token);
      if (generation != _generation || _disposed) {
        await _closeRoom();
        return false;
      }
      _retryAttempt = 0;
      _refreshParticipants();
      _set(VoiceStatus.connected);
      return true;
    } catch (error) {
      if (generation != _generation || _disposed) return false;
      await _closeRoom();
      _participants = const [];
      final failure = error is VoiceFailureException
          ? error.failure
          : VoiceFailure.unknown;
      if (reconnecting && _canRetryAfter(failure) && _scheduleRetry()) {
        return false;
      }
      _set(VoiceStatus.failed, failure: failure);
      return false;
    }
  }

  /// Leaves voice (the room stays open).
  Future<void> leave() async {
    _generation++;
    _retryTimer?.cancel();
    _backgroundTimer?.cancel();
    _backgroundSince = null;
    _micOn = false;
    _participants = const [];
    await _closeRoom();
    _set(VoiceStatus.idle);
  }

  Future<void> _closeRoom() async {
    final room = _room;
    final events = _roomEvents;
    _room = null;
    _roomEvents = null;
    // Stops events at once; nothing to wait for.
    unawaited(events?.cancel());
    if (room != null) {
      try {
        await room.dispose();
      } catch (_) {
        // Already gone.
      }
    }
  }

  // --- Room events and reconnecting --------------------------------------

  void _onRoomEvent(VoiceRoomEvent event) {
    switch (event) {
      case VoiceRoomChanged():
        _refreshParticipants();
        _notify();
      case VoiceRoomReconnecting():
        _reconnects++;
        if (_status == VoiceStatus.connected) _set(VoiceStatus.reconnecting);
      case VoiceRoomReconnected():
        if (_status == VoiceStatus.reconnecting) {
          _refreshParticipants();
          _set(VoiceStatus.connected);
        }
      case VoiceRoomDisconnected(
        :final canRetry,
        :final removed,
        :final reason,
      ):
        _lastDisconnect = reason ?? 'unknown';
        _onLost(canRetry: canRetry, removed: removed);
    }
  }

  /// The room gave up: join again with a fresh token, a few times.
  void _onLost({required bool canRetry, required bool removed}) {
    if (!isInVoice) return;
    _generation++;
    _micOn = false;
    _participants = const [];
    unawaited(_closeRoom());
    if (canRetry && _scheduleRetry()) return;
    _set(
      VoiceStatus.failed,
      failure: removed ? VoiceFailure.notAMember : VoiceFailure.unknown,
    );
  }

  static bool _canRetryAfter(VoiceFailure failure) =>
      failure == VoiceFailure.network || failure == VoiceFailure.unknown;

  bool _scheduleRetry() {
    if (_retryAttempt >= retryDelays.length) return false;
    final delay = retryDelays[_retryAttempt++];
    _set(VoiceStatus.reconnecting);
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_disposed || _status != VoiceStatus.reconnecting) return;
      _connect(reconnecting: true);
    });
    return true;
  }

  void _refreshParticipants() {
    final room = _room;
    _participants = room == null ? const [] : room.participants;
    // Newcomers get the chosen (or deafened) volume.
    _applyAllVolumes();
  }

  // --- Microphone, speaker and volumes ------------------------------------

  /// Turns the microphone on or off. The permission is asked for the first
  /// time it is turned on.
  Future<MicToggleResult> toggleMic() async {
    final room = _room;
    if (room == null || !isInVoice) return MicToggleResult.done;
    if (_micOn) {
      _micOn = false;
      _notify();
      await room.setMicrophoneEnabled(false);
      return MicToggleResult.done;
    }
    final permission = await _micPermission.request();
    switch (permission) {
      case MicPermissionResult.denied:
        return MicToggleResult.permissionDenied;
      case MicPermissionResult.permanentlyDenied:
        return MicToggleResult.permissionPermanentlyDenied;
      case MicPermissionResult.granted:
        break;
    }
    if (_room != room || !isInVoice) return MicToggleResult.done;
    _micOn = true;
    _notify();
    try {
      await room.setMicrophoneEnabled(true);
    } catch (_) {
      _micOn = false;
      _notify();
    }
    return MicToggleResult.done;
  }

  /// Opens the app settings (after the permission was denied).
  Future<void> openMicSettings() => _micPermission.openSettings();

  /// Mutes or unmutes every incoming voice on this device.
  void toggleDeafen() {
    _deafened = !_deafened;
    _applyAllVolumes();
    _notify();
  }

  /// Sets a member's volume on this device, 0 to 1.
  void setVolume(String id, double volume) {
    _volumes[id] = volume.clamp(0.0, 1.0);
    _applyVolume(id);
    _notify();
  }

  /// Mutes or unmutes a member on this device.
  void toggleMute(String id) {
    if (!_muted.remove(id)) _muted.add(id);
    _applyVolume(id);
    _notify();
  }

  /// The volume a member actually plays at.
  double effectiveVolumeOf(String id) =>
      _deafened || _muted.contains(id) ? 0 : volumeOf(id);

  void _applyAllVolumes() {
    for (final p in _participants) {
      if (!p.isLocal) _applyVolume(p.id);
    }
  }

  void _applyVolume(String id) {
    final room = _room;
    if (room == null) return;
    unawaited(
      room.setParticipantVolume(id, effectiveVolumeOf(id)).catchError((_) {}),
    );
  }

  // --- Background ----------------------------------------------------------

  /// Tell the controller about the app's lifecycle.
  void appLifecycleChanged(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _wentToBackground();
      case AppLifecycleState.resumed:
        _cameBack();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _wentToBackground() {
    if (_backgroundSince != null || !isInVoice) return;
    _backgroundSince = _clock();
    _micBeforeBackground = _micOn;
    if (_micOn) {
      _micOn = false;
      _notify();
      unawaited(_room?.setMicrophoneEnabled(false).catchError((_) {}));
    }
    _backgroundTimer?.cancel();
    _backgroundTimer = Timer(backgroundGrace, _dropForBackground);
  }

  void _cameBack() {
    final since = _backgroundSince;
    if (since == null) return;
    _backgroundTimer?.cancel();
    _backgroundSince = null;
    // The timer may not have run while the app was suspended.
    if (_clock().difference(since) >= backgroundGrace) {
      _dropForBackground();
      return;
    }
    if (_micBeforeBackground && isInVoice) {
      _micOn = true;
      _notify();
      unawaited(_room?.setMicrophoneEnabled(true).catchError((_) {}));
    }
  }

  Future<void> _dropForBackground() async {
    _backgroundTimer?.cancel();
    if (!isInVoice && _status != VoiceStatus.connecting) return;
    _generation++;
    _retryTimer?.cancel();
    _micOn = false;
    _participants = const [];
    await _closeRoom();
    _set(VoiceStatus.droppedInBackground);
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _retryTimer?.cancel();
    _backgroundTimer?.cancel();
    unawaited(_closeRoom());
    super.dispose();
  }
}
