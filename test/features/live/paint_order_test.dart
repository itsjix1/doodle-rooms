import 'dart:ui' as ui;

import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/ink_pixels.dart';
import '../../helpers/live_rooms.dart';

/// The order in which strokes are painted: the same on every device, and never
/// changed by saving.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Draws a line across the middle of the paper, over all the others.
  void across(LiveRoom room, ui.Color color, {required double y}) {
    room.canvas
      ..setTool(StrokeTool.pen)
      ..setColor(color)
      ..setWidth(60);
    room.draw(from: ui.Offset(120, y));
  }

  const pink = ui.Color(0xFFF07C9B);
  const teal = ui.Color(0xFF2F7A68);

  /// Runs [draw], then lets both members save, the second one first, and
  /// looks at both devices and a third one that opens the board at the end.
  Future<void> expectSavingChangesNothing(
    void Function(LiveRooms rooms, LiveRoom sara, LiveRoom laila) draw,
  ) async {
    final shots = <String, ui.Image>{};
    final orders = <String, List<String>>{};
    LiveRooms.run((rooms) {
      final sara = rooms.join(1);
      final laila = rooms.join(2);
      void look(String when, LiveRoom room) {
        shots['${room.userId} $when'] = room.screenshot();
        orders['${room.userId} $when'] = [for (final s in room.painted) s.id];
      }

      draw(rooms, sara, laila);
      rooms.wait(1);
      for (final room in [sara, laila]) {
        look('before', room);
      }
      for (final saving in [laila, sara]) {
        saving.canvasSession.save();
        rooms.wait(1);
        for (final room in [sara, laila]) {
          look('after ${saving.userId} saved', room);
        }
      }
      expect(rooms.strokes.saved(kLiveBoard), hasLength(sara.painted.length));
      look('after opening the board', rooms.join(3));
    });

    final first = await InkPixels.ofImage(shots.values.first);
    for (final MapEntry(:key, :value) in shots.entries.skip(1)) {
      expect(orders[key], orders.values.first, reason: key);
      expect(
        first.differenceTo(await InkPixels.ofImage(value)),
        0,
        reason: key,
      );
    }
  }

  test('saving does not move strokes under those of others', () async {
    await expectSavingChangesNothing((rooms, sara, laila) {
      for (var i = 0; i < 3; i++) {
        across(sara, pink, y: 300 + i * 12);
        rooms.wait(0.5);
        across(laila, teal, y: 306 + i * 12);
        rooms.wait(0.5);
      }
    });
  });

  test('saving does not make an eraser clear what came after it', () async {
    await expectSavingChangesNothing((rooms, sara, laila) {
      across(sara, pink, y: 300);
      rooms.wait(0.5);
      laila.canvas
        ..setTool(StrokeTool.eraser)
        ..setWidth(80);
      laila.draw(from: const ui.Offset(120, 300));
      rooms.wait(0.5);
      across(sara, teal, y: 310);
      rooms.wait(0.5);
    });
  });
}
