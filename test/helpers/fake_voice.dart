import 'dart:async';

import 'package:doodle_rooms/features/voice/data/mic_permission.dart';
import 'package:doodle_rooms/features/voice/data/voice_room.dart';
import 'package:doodle_rooms/features/voice/data/voice_token_repository.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';

/// Hands out tokens without a server; [failure] makes the next requests
/// fail.
class FakeVoiceTokens implements VoiceTokenRepository {
  final List<String> requests = [];
  VoiceFailure? failure;

  final List<({String boardId, String userId})> kicks = [];

  /// Failures of the next kicks, in order; then they work.
  final List<VoiceFailure> kickFailures = [];

  /// When set, requests wait for it.
  Completer<void>? gate;

  @override
  Future<VoiceCredentials> fetchToken(String boardId) async {
    requests.add(boardId);
    await gate?.future;
    if (failure != null) throw VoiceFailureException(failure!);
    return VoiceCredentials(
      token: 'token-${requests.length}',
      url: 'wss://voice.test',
    );
  }

  @override
  Future<void> kick({required String boardId, required String userId}) async {
    kicks.add((boardId: boardId, userId: userId));
    if (kickFailures.isNotEmpty) {
      throw VoiceFailureException(kickFailures.removeAt(0));
    }
  }
}

class FakeMicPermission implements MicPermission {
  MicPermissionResult result = MicPermissionResult.granted;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<MicPermissionResult> request() async {
    requests++;
    return result;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// In-memory voice room. Tests add remote people and play their speech.
class FakeVoiceRoom implements VoiceRoom {
  FakeVoiceRoom({this.localId = 'user-1', this.localName = 'سارة'});

  final String localId;
  final String localName;

  bool connected = false;
  bool disposed = false;
  String? connectedToken;
  bool micEnabled = false;
  final List<bool> micCalls = [];
  final Map<String, double> volumes = {};

  /// Makes [connect] throw.
  Object? connectError;

  final List<VoiceParticipantInfo> _remote = [];
  bool _localSpeaking = false;
  final StreamController<VoiceRoomEvent> _events = StreamController.broadcast(
    sync: true,
  );

  @override
  Stream<VoiceRoomEvent> get events => _events.stream;

  @override
  Future<void> connect(String url, String token) async {
    if (connectError != null) throw connectError!;
    connected = true;
    connectedToken = token;
  }

  @override
  Future<void> disconnect() async => connected = false;

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    micEnabled = enabled;
    micCalls.add(enabled);
  }

  @override
  Future<void> setParticipantVolume(String id, double volume) async =>
      volumes[id] = volume;

  @override
  List<VoiceParticipantInfo> get participants => [
    VoiceParticipantInfo(
      id: localId,
      name: localName,
      color: '#F07C9B',
      isLocal: true,
      isSpeaking: _localSpeaking,
      micOn: micEnabled,
    ),
    ..._remote,
  ];

  void addRemote(
    String id,
    String name, {
    String color = '#B9AEF5',
    bool micOn = true,
  }) {
    _remote.add(
      VoiceParticipantInfo(
        id: id,
        name: name,
        color: color,
        isLocal: false,
        isSpeaking: false,
        micOn: micOn,
      ),
    );
    _events.add(const VoiceRoomChanged());
  }

  void removeRemote(String id) {
    _remote.removeWhere((p) => p.id == id);
    _events.add(const VoiceRoomChanged());
  }

  void setSpeaking(String id, bool speaking) {
    if (id == localId) {
      _localSpeaking = speaking;
    } else {
      final i = _remote.indexWhere((p) => p.id == id);
      final p = _remote[i];
      _remote[i] = VoiceParticipantInfo(
        id: p.id,
        name: p.name,
        color: p.color,
        isLocal: false,
        isSpeaking: speaking,
        micOn: p.micOn,
      );
    }
    _events.add(const VoiceRoomChanged());
  }

  void emit(VoiceRoomEvent event) => _events.add(event);

  @override
  Future<void> dispose() async {
    connected = false;
    disposed = true;
    await _events.close();
  }
}

/// Creates [FakeVoiceRoom]s and keeps them, newest last.
class FakeVoiceRooms {
  final List<FakeVoiceRoom> rooms = [];
  Object? nextConnectError;

  FakeVoiceRoom get last => rooms.last;

  VoiceRoom create() {
    final room = FakeVoiceRoom()..connectError = nextConnectError;
    nextConnectError = null;
    rooms.add(room);
    return room;
  }
}

/// Everything voice needs, faked, for [pumpApp].
class FakeVoice {
  final FakeVoiceTokens tokens = FakeVoiceTokens();
  final FakeVoiceRooms rooms = FakeVoiceRooms();
  final FakeMicPermission permission = FakeMicPermission();
}
