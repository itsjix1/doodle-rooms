import 'package:clock/clock.dart';
import 'package:doodle_rooms/features/live/application/live_pacer.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class _Source implements PacedSource {
  int urgent = 0;
  int others = 0;

  /// When each message went out, in ms; urgent ones are negative.
  final List<int> sent = [];

  int get _now => clock.now().millisecondsSinceEpoch;

  @override
  bool get hasUrgent => urgent > 0;

  @override
  void sendUrgent() {
    urgent--;
    sent.add(-_now);
  }

  @override
  Duration? get due => others > 0 ? Duration.zero : null;

  @override
  void sendNext() {
    others--;
    sent.add(_now);
  }
}

void main() {
  late _Source source;
  late LivePacer pacer;

  void run(void Function(FakeAsync time) body) => fakeAsync((time) {
    source = _Source();
    pacer = LivePacer(source);
    body(time);
    pacer.stop();
  }, initialTime: DateTime(2026, 12, 24));

  test('ten messages a second at most, however few devices', () {
    run((time) {
      source.others = 1000;
      pacer.start(again: false);
      time.elapse(const Duration(seconds: 10));
      expect(source.sent.length, inInclusiveRange(98, 103));
    });
  });

  test('a room stays under 60 a second with deliveries', () {
    for (final (devices, drawing) in [(2, 1), (2, 2), (3, 3), (4, 1), (4, 4)]) {
      run((time) {
        pacer.share(devices: devices, drawing: drawing);
        source.others = 1000;
        pacer.start(again: false);
        time.elapse(const Duration(seconds: 20));
        final counted = source.sent.length * devices * drawing / 20;
        expect(counted, inInclusiveRange(15, 60), reason: '$devices/$drawing');
      });
    }
  });

  test('any number of urgent messages goes out, first, and then it rests', () {
    for (var count = 1; count <= 12; count++) {
      run((time) {
        pacer.start(again: false);
        source
          ..urgent = count
          ..others = 3;
        pacer.wake();
        time.elapse(const Duration(seconds: 3));
        expect(source.urgent, 0, reason: '$count');
        expect(source.others, 0, reason: '$count');
        expect(source.sent.take(count).every((at) => at < 0), isTrue);
        expect(time.pendingTimers, isEmpty);
      });
    }
  });

  test(
    'after a lost connection it starts slowly, and slower the next time',
    () {
      run((time) {
        int inThreeSeconds() {
          source
            ..sent.clear()
            ..others = 1000;
          pacer.start(again: true);
          time.elapse(const Duration(seconds: 3));
          pacer.stop();
          return source.sent.length;
        }

        final first = inThreeSeconds();
        final second = inThreeSeconds();
        expect(first, lessThan(16));
        expect(second, lessThan(first));
        // Nothing while the channel is lost.
        source.sent.clear();
        pacer.wake();
        time.elapse(const Duration(seconds: 5));
        expect(source.sent, isEmpty);
        // Back to normal later.
        pacer.start(again: true);
        time.elapse(const Duration(seconds: 30));
        source.sent.clear();
        time.elapse(const Duration(seconds: 5));
        expect(source.sent.length, inInclusiveRange(48, 52));
      });
    },
  );
}
