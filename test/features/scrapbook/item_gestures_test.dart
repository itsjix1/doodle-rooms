import 'dart:math' as math;

import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:doodle_rooms/features/scrapbook/domain/item_gestures.dart';
import 'package:flutter_test/flutter_test.dart';

/// One item of 100 x 100 at (200, 200); the screen shows the canvas at half
/// size.
class _Target implements ItemGestureTarget {
  ItemTransform item = ItemTransform(center: const Offset(200, 200));
  bool locked = false;
  final List<String> log = [];
  final List<(Offset, double)> view = [];

  @override
  Offset toLogical(Offset position) => position * 2;

  @override
  String? itemAt(Offset position) {
    final d = toLogical(position) - item.center;
    return d.dx.abs() <= 50 && d.dy.abs() <= 50 ? 'item' : null;
  }

  @override
  ItemTransform? grab(String id) {
    log.add(locked ? 'refused' : 'grab');
    return locked ? null : item;
  }

  @override
  void moveItem(ItemTransform transform) => item = transform;

  @override
  void releaseItem() => log.add('release');

  @override
  void cancelItem() => log.add('cancel');

  @override
  void tap(String? id) => log.add('tap $id');

  @override
  void viewStart(Offset focal, double span) {
    log.add('view');
    view.add((focal, span));
  }

  @override
  void viewUpdate(Offset focal, double span) => view.add((focal, span));

  @override
  void viewEnd() => log.add('view end');
}

void main() {
  late _Target target;
  late ItemGestureTracker tracker;
  const onItem = Offset(100, 100);
  const beside = Offset(300, 300);

  setUp(() {
    target = _Target();
    tracker = ItemGestureTracker(target);
  });

  test('a tap selects the item, or nothing', () {
    tracker
      ..pointerDown(1, onItem)
      ..pointerMove(1, onItem + const Offset(3, 0))
      ..pointerUp(1)
      ..pointerDown(2, beside)
      ..pointerUp(2);
    expect(target.log, ['tap item', 'tap null']);
  });

  test('one finger moves the item exactly as far as it went', () {
    tracker
      ..pointerDown(1, onItem)
      ..pointerMove(1, onItem + const Offset(20, 0))
      ..pointerMove(1, onItem + const Offset(30, 10))
      ..pointerUp(1);
    expect(target.log, ['grab', 'release']);
    expect(target.item.center, const Offset(260, 220));
  });

  test('two fingers scale and turn, and one may go on moving', () {
    tracker
      ..pointerDown(1, onItem + const Offset(-10, 0))
      ..pointerDown(2, onItem + const Offset(10, 0))
      ..pointerMove(1, onItem + const Offset(0, -20))
      ..pointerMove(2, onItem + const Offset(0, 20));
    expect(target.item.scale, 2);
    expect(target.item.rotation, closeTo(math.pi / 2, 1e-3));
    expect(target.item.center, const Offset(200, 200));

    tracker
      ..pointerUp(1)
      ..pointerMove(2, onItem + const Offset(5, 20));
    expect(target.item.center, const Offset(210, 200));
    expect(target.item.scale, 2);
    tracker.pointerUp(2);
    expect(target.log, ['grab', 'release']);
  });

  test('the second finger may be next to the item, or come first', () {
    tracker
      ..pointerDown(1, beside)
      ..pointerDown(2, onItem);
    expect(target.log, ['grab']);
    tracker
      ..pointerUp(1)
      ..pointerUp(2);
    expect(target.log, ['grab', 'release']);
  });

  test('beside the items, one finger pans and two zoom the view', () {
    tracker
      ..pointerDown(1, beside)
      ..pointerMove(1, beside + const Offset(20, 0))
      ..pointerDown(2, beside + const Offset(0, 100))
      ..pointerMove(2, beside + const Offset(0, 120))
      ..pointerUp(1)
      ..pointerMove(2, beside)
      ..pointerUp(2);
    expect(target.log, ['view', 'view end', 'view', 'view end']);
    expect(target.view.first, (beside, 0.0));
    expect(target.view[1], (beside + const Offset(20, 0), 0.0));
    expect(target.view.last.$2, greaterThan(100));
  });

  test('an item held by someone else does not move', () {
    target.locked = true;
    tracker
      ..pointerDown(1, onItem)
      ..pointerMove(1, beside)
      ..pointerMove(1, beside * 2)
      ..pointerUp(1);
    expect(target.log, ['refused']);
    expect(target.item.center, const Offset(200, 200));

    // The next touch starts afresh.
    target.locked = false;
    tracker
      ..pointerDown(2, onItem)
      ..pointerMove(2, beside)
      ..pointerUp(2);
    expect(target.log, ['refused', 'grab', 'release']);
  });

  test('a cancelled touch puts the item back', () {
    tracker
      ..pointerDown(1, onItem)
      ..pointerMove(1, beside)
      ..pointerCancel(1);
    expect(target.log, ['grab', 'cancel']);
  });

  test('a third finger changes nothing', () {
    tracker
      ..pointerDown(1, onItem)
      ..pointerDown(2, onItem + const Offset(10, 0))
      ..pointerDown(3, beside)
      ..pointerMove(3, Offset.zero)
      ..pointerUp(3);
    expect(target.item.center, const Offset(200, 200));
    expect(target.log, ['grab']);
  });
}
