import 'dart:async';

import 'package:doodle_rooms/features/voice/application/voice_controller.dart';
import 'package:doodle_rooms/features/voice/data/mic_permission.dart';
import 'package:doodle_rooms/features/voice/data/voice_room.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_voice.dart';

void main() {
  late FakeVoiceTokens tokens;
  late FakeVoiceRooms rooms;
  late FakeMicPermission permission;
  late DateTime now;

  setUp(() {
    tokens = FakeVoiceTokens();
    rooms = FakeVoiceRooms();
    permission = FakeMicPermission();
    now = DateTime(2026, 12, 18, 12);
  });

  VoiceController controller() => VoiceController(
    boardId: 'board-1',
    tokens: tokens,
    createRoom: rooms.create,
    micPermission: permission,
    clock: () => now,
  );

  test('joins with a fresh token and the microphone off', () async {
    final voice = controller();
    expect(voice.status, VoiceStatus.idle);

    final joining = voice.join();
    expect(voice.status, VoiceStatus.connecting);
    await joining;

    expect(voice.status, VoiceStatus.connected);
    expect(tokens.requests, ['board-1']);
    expect(rooms.last.connectedToken, 'token-1');
    expect(voice.micOn, isFalse);
    expect(rooms.last.micCalls, isEmpty, reason: 'mic never published');
    expect(permission.requests, 0, reason: 'no permission until mic on');
    expect(voice.participants.single.isLocal, isTrue);
    voice.dispose();
  });

  test('a failed token request reports why', () async {
    tokens.failure = VoiceFailure.voiceNotAvailable;
    final voice = controller();
    await voice.join();

    expect(voice.status, VoiceStatus.failed);
    expect(voice.failure, VoiceFailure.voiceNotAvailable);
    expect(rooms.rooms, isEmpty);

    // Trying again works once the cause is gone.
    tokens.failure = null;
    await voice.join();
    expect(voice.status, VoiceStatus.connected);
    expect(voice.failure, isNull);
    voice.dispose();
  });

  test('a room that cannot connect is a failure and is released', () async {
    rooms.nextConnectError = Exception('no route');
    final voice = controller();
    await voice.join();

    expect(voice.status, VoiceStatus.failed);
    expect(voice.failure, VoiceFailure.unknown);
    expect(rooms.last.disposed, isTrue);
    voice.dispose();
  });

  group('microphone', () {
    test('asks for the permission the first time it is turned on', () async {
      final voice = controller();
      await voice.join();

      expect(await voice.toggleMic(), MicToggleResult.done);
      expect(permission.requests, 1);
      expect(voice.micOn, isTrue);
      expect(rooms.last.micEnabled, isTrue);

      expect(await voice.toggleMic(), MicToggleResult.done);
      expect(voice.micOn, isFalse);
      expect(rooms.last.micCalls, [true, false]);
      voice.dispose();
    });

    test('stays off when the permission is denied', () async {
      final voice = controller();
      await voice.join();

      permission.result = MicPermissionResult.denied;
      expect(await voice.toggleMic(), MicToggleResult.permissionDenied);
      expect(voice.micOn, isFalse);
      expect(rooms.last.micCalls, isEmpty);

      permission.result = MicPermissionResult.permanentlyDenied;
      expect(
        await voice.toggleMic(),
        MicToggleResult.permissionPermanentlyDenied,
      );
      expect(voice.micOn, isFalse);

      await voice.openMicSettings();
      expect(permission.settingsOpened, 1);
      voice.dispose();
    });

    test('does nothing outside voice', () async {
      final voice = controller();
      expect(await voice.toggleMic(), MicToggleResult.done);
      expect(permission.requests, 0);
      voice.dispose();
    });
  });

  group('volumes', () {
    test('per member volume and mute are applied locally', () async {
      final voice = controller();
      await voice.join();
      rooms.last.addRemote('user-2', 'ليلى');

      expect(voice.volumeOf('user-2'), 1);
      expect(rooms.last.volumes['user-2'], 1);

      voice.setVolume('user-2', 0.4);
      expect(voice.volumeOf('user-2'), 0.4);
      expect(rooms.last.volumes['user-2'], 0.4);

      voice.setVolume('user-2', 1.7);
      expect(voice.volumeOf('user-2'), 1, reason: 'clamped');

      voice.toggleMute('user-2');
      expect(voice.isMuted('user-2'), isTrue);
      expect(rooms.last.volumes['user-2'], 0);
      voice.toggleMute('user-2');
      expect(rooms.last.volumes['user-2'], 1);
      voice.dispose();
    });

    test('deafen silences everyone, newcomers too, and keeps the '
        'chosen volumes', () async {
      final voice = controller();
      await voice.join();
      rooms.last.addRemote('user-2', 'ليلى');
      voice.setVolume('user-2', 0.6);

      voice.toggleDeafen();
      expect(voice.deafened, isTrue);
      expect(rooms.last.volumes['user-2'], 0);

      rooms.last.addRemote('user-3', 'عمر');
      expect(rooms.last.volumes['user-3'], 0);

      voice.toggleDeafen();
      expect(rooms.last.volumes['user-2'], 0.6);
      expect(rooms.last.volumes['user-3'], 1);
      voice.dispose();
    });
  });

  test('tracks who is speaking', () async {
    final voice = controller();
    await voice.join();
    rooms.last.addRemote('user-2', 'ليلى');
    var notified = 0;
    voice.addListener(() => notified++);

    rooms.last.setSpeaking('user-2', true);
    expect(voice.speakingIds, {'user-2'});
    rooms.last.setSpeaking('user-1', true);
    expect(voice.speakingIds, {'user-1', 'user-2'});
    rooms.last.setSpeaking('user-2', false);
    expect(voice.speakingIds, {'user-1'});
    expect(notified, 3);

    rooms.last.removeRemote('user-2');
    expect(voice.participants.map((p) => p.id), ['user-1']);
    voice.dispose();
  });

  group('connection', () {
    test(
      'shows reconnecting while the room gets the connection back',
      () async {
        final voice = controller();
        await voice.join();

        rooms.last.emit(const VoiceRoomReconnecting());
        expect(voice.status, VoiceStatus.reconnecting);
        expect(voice.isInVoice, isTrue);
        rooms.last.emit(const VoiceRoomReconnected());
        expect(voice.status, VoiceStatus.connected);
        voice.dispose();
      },
    );

    test('joins again with a new token when the room gives up', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();
        final first = rooms.last;

        first.emit(const VoiceRoomDisconnected(canRetry: true));
        async.flushMicrotasks();
        expect(voice.status, VoiceStatus.reconnecting);
        expect(first.disposed, isTrue);

        async.elapse(const Duration(seconds: 2));
        expect(voice.status, VoiceStatus.connected);
        expect(rooms.rooms, hasLength(2));
        expect(rooms.last.connectedToken, 'token-2');
        voice.dispose();
      });
    });

    test('gives up after the retries', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();
        tokens.failure = VoiceFailure.network;

        rooms.last.emit(const VoiceRoomDisconnected(canRetry: true));
        async.elapse(const Duration(seconds: 30));
        expect(voice.status, VoiceStatus.failed);
        expect(voice.failure, VoiceFailure.network);
        expect(tokens.requests, hasLength(4), reason: 'join + 3 retries');
        voice.dispose();
      });
    });

    test('does not retry when removed or replaced', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();

        rooms.last.emit(const VoiceRoomDisconnected(canRetry: false));
        async.elapse(const Duration(seconds: 30));
        expect(voice.status, VoiceStatus.failed);
        expect(rooms.rooms, hasLength(1));
        voice.dispose();
      });
    });

    test('being taken out of the room reads as not a member', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();

        rooms.last.emit(
          const VoiceRoomDisconnected(canRetry: false, removed: true),
        );
        async.elapse(const Duration(seconds: 30));
        expect(voice.status, VoiceStatus.failed);
        expect(voice.failure, VoiceFailure.notAMember);
        expect(tokens.requests, hasLength(1), reason: 'no new token');
        voice.dispose();
      });
    });

    test('a board refusal while rejoining is not retried', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();
        tokens.failure = VoiceFailure.boardClosed;

        rooms.last.emit(const VoiceRoomDisconnected(canRetry: true));
        async.elapse(const Duration(seconds: 30));
        expect(voice.failure, VoiceFailure.boardClosed);
        expect(tokens.requests, hasLength(2));
        voice.dispose();
      });
    });
  });

  group('background', () {
    test('drops voice after a minute in the background', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();
        voice.toggleMic();
        async.flushMicrotasks();
        final room = rooms.last;

        voice.appLifecycleChanged(AppLifecycleState.paused);
        async.flushMicrotasks();
        expect(voice.micOn, isFalse, reason: 'mic muted in the background');
        expect(room.micEnabled, isFalse);
        expect(voice.status, VoiceStatus.connected);

        async.elapse(const Duration(seconds: 59));
        expect(voice.status, VoiceStatus.connected);
        async.elapse(const Duration(seconds: 1));
        expect(voice.status, VoiceStatus.droppedInBackground);
        expect(room.disposed, isTrue);

        voice.appLifecycleChanged(AppLifecycleState.resumed);
        expect(voice.status, VoiceStatus.droppedInBackground);

        // Rejoin.
        voice.join();
        async.flushMicrotasks();
        expect(voice.status, VoiceStatus.connected);
        expect(voice.micOn, isFalse);
        voice.dispose();
      });
    });

    test('a quick return keeps voice and turns the mic back on', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();
        voice.toggleMic();
        async.flushMicrotasks();

        voice.appLifecycleChanged(AppLifecycleState.hidden);
        voice.appLifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(seconds: 20));
        voice.appLifecycleChanged(AppLifecycleState.resumed);
        async.flushMicrotasks();

        expect(voice.status, VoiceStatus.connected);
        expect(voice.micOn, isTrue);
        expect(rooms.last.micCalls, [true, false, true]);
        async.elapse(const Duration(minutes: 2));
        expect(voice.status, VoiceStatus.connected, reason: 'timer cancelled');
        voice.dispose();
      });
    });

    test('a suspended app that comes back late drops voice', () {
      fakeAsync((async) {
        final voice = controller();
        voice.join();
        async.flushMicrotasks();

        voice.appLifecycleChanged(AppLifecycleState.paused);
        // Suspended: no timers ran, but the clock moved on.
        now = now.add(const Duration(minutes: 5));
        voice.appLifecycleChanged(AppLifecycleState.resumed);
        async.flushMicrotasks();
        expect(voice.status, VoiceStatus.droppedInBackground);
        voice.dispose();
      });
    });
  });

  test('leave and dispose disconnect', () async {
    final voice = controller();
    await voice.join();
    final first = rooms.last;
    await voice.leave();
    expect(voice.status, VoiceStatus.idle);
    expect(first.disposed, isTrue);
    expect(voice.participants, isEmpty);

    await voice.join();
    final second = rooms.last;
    voice.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(second.disposed, isTrue);
  });

  test('leaving while joining does not connect afterwards', () async {
    tokens.gate = Completer();
    final voice = controller();
    final joining = voice.join();
    await voice.leave();
    tokens.gate!.complete();
    await joining;

    expect(voice.status, VoiceStatus.idle);
    expect(rooms.rooms, isEmpty);
    voice.dispose();
  });
}
