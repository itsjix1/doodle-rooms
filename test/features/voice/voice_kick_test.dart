import 'package:doodle_rooms/features/voice/application/voice_kick.dart';
import 'package:doodle_rooms/features/voice/domain/voice_failure.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_voice.dart';

void main() {
  late FakeVoiceTokens tokens;
  setUp(() => tokens = FakeVoiceTokens());

  test('kicks once when it works', () async {
    expect(await kickFromVoice(tokens, boardId: 'b', userId: 'u2'), isTrue);
    expect(tokens.kicks, [(boardId: 'b', userId: 'u2')]);
  });

  test('tries again until it works', () {
    fakeAsync((async) {
      tokens.kickFailures.addAll([VoiceFailure.network, VoiceFailure.unknown]);
      bool? done;
      kickFromVoice(tokens, boardId: 'b', userId: 'u2').then((v) => done = v);
      async.flushMicrotasks();
      expect(tokens.kicks, hasLength(1));
      async.elapse(const Duration(seconds: 2));
      expect(tokens.kicks, hasLength(2));
      expect(done, isNull);
      async.elapse(const Duration(seconds: 5));
      expect(tokens.kicks, hasLength(3));
      expect(done, isTrue);
    });
  });

  test('gives up in the end', () {
    fakeAsync((async) {
      tokens.kickFailures.addAll(List.filled(10, VoiceFailure.network));
      bool? done;
      kickFromVoice(tokens, boardId: 'b', userId: 'u2').then((v) => done = v);
      async.elapse(const Duration(minutes: 5));
      expect(tokens.kicks, hasLength(4));
      expect(done, isFalse);
    });
  });
}
