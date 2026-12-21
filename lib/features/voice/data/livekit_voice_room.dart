import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

import 'voice_room.dart';

/// [VoiceRoom] on a LiveKit room, audio only.
class LiveKitVoiceRoom implements VoiceRoom {
  LiveKitVoiceRoom()
    : _room = lk.Room(
        roomOptions: const lk.RoomOptions(
          // Voice only: nothing to adapt, and silence costs no bandwidth.
          adaptiveStream: false,
          dynacast: false,
          defaultAudioPublishOptions: lk.AudioPublishOptions(dtx: true),
        ),
      ) {
    _listener = _room.createListener()
      ..on<lk.ParticipantConnectedEvent>((_) => _changed())
      ..on<lk.ParticipantDisconnectedEvent>((_) => _changed())
      ..on<lk.ActiveSpeakersChangedEvent>((_) => _changed())
      ..on<lk.TrackPublishedEvent>((_) => _changed())
      ..on<lk.TrackUnpublishedEvent>((_) => _changed())
      ..on<lk.TrackMutedEvent>((_) => _changed())
      ..on<lk.TrackUnmutedEvent>((_) => _changed())
      ..on<lk.LocalTrackPublishedEvent>((_) => _changed())
      ..on<lk.LocalTrackUnpublishedEvent>((_) => _changed())
      ..on<lk.ParticipantNameUpdatedEvent>((_) => _changed())
      ..on<lk.ParticipantMetadataUpdatedEvent>((_) => _changed())
      ..on<lk.TrackSubscribedEvent>((event) {
        // A new track plays at the volume chosen for its participant.
        final volume = _volumes[event.participant.identity];
        if (volume != null) _applyVolume(event.track, volume);
        _changed();
      })
      ..on<lk.RoomReconnectingEvent>(
        (_) => _events.add(const VoiceRoomReconnecting()),
      )
      ..on<lk.RoomReconnectedEvent>(
        (_) => _events.add(const VoiceRoomReconnected()),
      )
      ..on<lk.RoomDisconnectedEvent>((event) {
        if (_leaving) return;
        _events.add(
          VoiceRoomDisconnected(
            canRetry: _canRetry(event.reason),
            removed: event.reason == lk.DisconnectReason.participantRemoved,
            reason: event.reason?.name ?? 'unknown',
          ),
        );
      });
  }

  final lk.Room _room;
  late final lk.EventsListener<lk.RoomEvent> _listener;
  final StreamController<VoiceRoomEvent> _events = StreamController.broadcast();
  final Map<String, double> _volumes = {};
  bool _leaving = false;

  static bool _canRetry(lk.DisconnectReason? reason) => switch (reason) {
    lk.DisconnectReason.duplicateIdentity ||
    lk.DisconnectReason.participantRemoved ||
    lk.DisconnectReason.roomDeleted ||
    lk.DisconnectReason.clientInitiated => false,
    _ => true,
  };

  void _changed() {
    if (!_events.isClosed) _events.add(const VoiceRoomChanged());
  }

  @override
  Stream<VoiceRoomEvent> get events => _events.stream;

  @override
  Future<void> connect(String url, String token) => _room.connect(url, token);

  @override
  Future<void> disconnect() async {
    _leaving = true;
    await _room.disconnect();
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room.localParticipant?.setMicrophoneEnabled(enabled);
  }

  @override
  Future<void> setParticipantVolume(String id, double volume) async {
    _volumes[id] = volume;
    final participant = _room.remoteParticipants[id];
    if (participant == null) return;
    for (final publication in participant.audioTrackPublications) {
      final track = publication.track;
      if (track != null) await _applyVolume(track, volume);
    }
  }

  static Future<void> _applyVolume(lk.Track track, double volume) async {
    if (track is! lk.RemoteAudioTrack) return;
    try {
      await rtc.Helper.setVolume(volume, track.mediaStreamTrack);
    } catch (_) {
      // The track went away meanwhile.
    }
  }

  @override
  List<VoiceParticipantInfo> get participants {
    final local = _room.localParticipant;
    return [
      if (local != null) _info(local, isLocal: true),
      for (final remote in _room.remoteParticipants.values)
        _info(remote, isLocal: false),
    ];
  }

  static VoiceParticipantInfo _info(
    lk.Participant participant, {
    required bool isLocal,
  }) => VoiceParticipantInfo(
    id: participant.identity,
    name: participant.name,
    color: participant.metadata ?? '',
    isLocal: isLocal,
    isSpeaking: participant.isSpeaking,
    micOn: participant.hasAudio && !participant.isMuted,
  );

  @override
  Future<void> dispose() async {
    _leaving = true;
    await _listener.dispose();
    await _room.disconnect();
    await _room.dispose();
    await _events.close();
  }
}
