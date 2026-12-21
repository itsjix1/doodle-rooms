import 'dart:async';

/// Someone in a voice room, as the room knows them.
class VoiceParticipantInfo {
  const VoiceParticipantInfo({
    required this.id,
    required this.name,
    required this.color,
    required this.isLocal,
    required this.isSpeaking,
    required this.micOn,
  });

  /// The user id (the token's identity).
  final String id;

  /// Display name from the token.
  final String name;

  /// Avatar colour (#RRGGBB) from the token's metadata; may be empty.
  final String color;
  final bool isLocal;
  final bool isSpeaking;

  /// Publishing an unmuted microphone.
  final bool micOn;
}

/// What happened in a [VoiceRoom].
sealed class VoiceRoomEvent {
  const VoiceRoomEvent();
}

/// Participants joined or left, started or stopped speaking, or turned
/// their microphone on or off.
class VoiceRoomChanged extends VoiceRoomEvent {
  const VoiceRoomChanged();
}

/// The connection dropped; the room is trying to get it back.
class VoiceRoomReconnecting extends VoiceRoomEvent {
  const VoiceRoomReconnecting();
}

class VoiceRoomReconnected extends VoiceRoomEvent {
  const VoiceRoomReconnected();
}

/// The room disconnected without being asked to. [canRetry] is false when
/// joining again would not help (removed, the same user joined elsewhere,
/// the room was deleted). [removed] when the server took this user out:
/// they are no longer a member of the board. [reason] names why, as the
/// voice service said (for diagnostics).
class VoiceRoomDisconnected extends VoiceRoomEvent {
  const VoiceRoomDisconnected({
    required this.canRetry,
    this.removed = false,
    this.reason,
  });

  final bool canRetry;
  final bool removed;
  final String? reason;
}

/// A voice room connection: LiveKit in the app, a fake in tests. One
/// instance connects once; joining again uses a new one.
abstract interface class VoiceRoom {
  /// Connects with the microphone off. Throws when it cannot connect.
  Future<void> connect(String url, String token);

  Future<void> disconnect();

  /// Publishes or mutes the microphone. The app asks for the permission
  /// first.
  Future<void> setMicrophoneEnabled(bool enabled);

  /// Local playback volume of a remote participant, 0 to 1.
  Future<void> setParticipantVolume(String id, double volume);

  /// Everyone in the room, this device first.
  List<VoiceParticipantInfo> get participants;

  Stream<VoiceRoomEvent> get events;

  /// Releases everything (disconnects first if needed).
  Future<void> dispose();
}

typedef VoiceRoomFactory = VoiceRoom Function();
