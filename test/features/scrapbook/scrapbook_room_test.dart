import 'dart:async';
import 'dart:typed_data';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/live/domain/live_protocol.dart';
import 'package:doodle_rooms/features/scrapbook/data/camera_permission.dart';
import 'package:doodle_rooms/features/scrapbook/domain/board_item.dart';
import 'package:doodle_rooms/features/scrapbook/presentation/items_layer.dart';
import 'package:doodle_rooms/features/scrapbook/presentation/note_editor_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

const _noteId = '00000000-0000-4000-8000-000000000001';

void main() {
  late FakeBoardsRepository boards;
  late FakeStrokesRepository strokes;
  late FakeRealtimeHub hub;
  late FakeScrapbook scrapbook;
  late String boardId;

  final laila = FakeBoardsRepository.member('u2', 'ليلى', minutesAgo: 5);
  final photoBytes = solidJpeg(400, 300, Colors.red);

  setUp(() {
    boards = FakeBoardsRepository();
    strokes = FakeStrokesRepository();
    hub = FakeRealtimeHub();
    scrapbook = FakeScrapbook()..photos.photo = photoBytes;
    boardId = boards
        .addBoard(
          code: 'ABCD2345',
          type: BoardType.scrapbook,
          boardMembers: [FakeBoardsRepository.me, laila],
        )
        .id;
  });

  BoardItem seedNote({
    String text = 'يوم جميل',
    String author = 'user-1',
    Offset center = const Offset(540, 720),
  }) => scrapbook.server.seed(
    boardId,
    BoardItem(
      id: _noteId,
      authorId: author,
      content: NoteContent(text: text, color: const Color(0xFF1E1E24)),
      transform: ItemTransform(center: center),
      z: 1,
      version: 1,
    ),
  );

  Future<ProviderContainer> openRoom(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      strokes: strokes,
      realtime: hub,
      scrapbook: scrapbook,
    );
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> arrange(WidgetTester tester) async {
    await tester.tap(find.text('صور ونصوص'));
    await tester.pumpAndSettle();
  }

  /// Where the logical [point] of the canvas is on the screen.
  Offset onScreen(WidgetTester tester, Offset point) {
    final CanvasController controller = tester
        .widget<ItemsLayer>(find.byType(ItemsLayer))
        .controller;
    return tester.getTopLeft(find.byType(ItemsLayer)) +
        controller.viewport.toScreen(point);
  }

  BoardItem stored() => scrapbook.server.of(boardId).values.single;

  testWidgets('a free board has no photos or notes', (tester) async {
    boardId = boards.addBoard().id;
    await openRoom(tester);
    expect(find.byType(ItemsLayer), findsNothing);
    expect(find.text('صور ونصوص'), findsNothing);
  });

  testWidgets('a photo from the gallery is uploaded and selected', (
    tester,
  ) async {
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('المعرض'));
    await tester.pumpAndSettle();

    final item = stored();
    final path = (item.content as ImageContent).path;
    expect(path, '$boardId/${item.id}.jpg');
    expect(scrapbook.media.files[path], photoBytes);
    expect(scrapbook.camera.requests, 0, reason: 'the gallery needs nothing');
    expect(hub.sentPayloads(LiveEvent.itemUpsert), hasLength(1));
    // Selected, with its actions.
    expect(find.byTooltip('حذف العنصر'), findsOneWidget);
  });

  testWidgets('a photo that fails can be retried or given up', (tester) async {
    scrapbook.media.uploadFailures.add(BoardFailure.invalidItem);
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('المعرض'));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر حفظ هذا العنصر.'), findsOneWidget);
    expect(scrapbook.server.of(boardId), isEmpty);

    await tester.tap(find.text('حاول مرة أخرى'));
    await tester.pumpAndSettle();
    expect(scrapbook.server.of(boardId), hasLength(1));
  });

  testWidgets('a file that is no picture is refused', (tester) async {
    scrapbook.photos.photo = Uint8List(0);
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('المعرض'));
    await tester.pumpAndSettle();
    expect(
      find.text('لا يمكن استخدام هذا الملف كصورة. اختر صورة أخرى.'),
      findsOneWidget,
    );
  });

  testWidgets('changing your mind in the gallery does nothing', (tester) async {
    scrapbook.photos.photo = null;
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('المعرض'));
    await tester.pumpAndSettle();
    expect(scrapbook.server.upserts, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  group('camera', () {
    Future<void> tapCamera(WidgetTester tester) async {
      await openRoom(tester);
      await arrange(tester);
      await tester.tap(find.text('الكاميرا'));
      await tester.pumpAndSettle();
    }

    testWidgets('says why before the system asks', (tester) async {
      await tapCamera(tester);
      expect(find.text('استخدام الكاميرا'), findsOneWidget);
      expect(scrapbook.camera.requests, 0);

      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(scrapbook.camera.requests, 1);
      expect(scrapbook.photos.cameraCalls, 1);
      expect(stored().isImage, isTrue);
    });

    testWidgets('not now', (tester) async {
      await tapCamera(tester);
      await tester.tap(find.text('ليس الآن'));
      await tester.pumpAndSettle();
      expect(scrapbook.camera.requests, 0);
      expect(scrapbook.photos.cameraCalls, 0);
    });

    testWidgets('a refusal points to the gallery', (tester) async {
      scrapbook.camera.answer = CameraPermissionResult.denied;
      await tapCamera(tester);
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(
        find.text('لم يُسمح باستخدام الكاميرا. يمكنك اختيار صورة من المعرض.'),
        findsOneWidget,
      );
      expect(scrapbook.photos.cameraCalls, 0);
    });

    testWidgets('a refusal for good points to the settings', (tester) async {
      scrapbook.camera.answer = CameraPermissionResult.permanentlyDenied;
      await tapCamera(tester);
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فتح الإعدادات'));
      await tester.pumpAndSettle();
      expect(scrapbook.camera.settingsOpened, 1);
    });
  });

  testWidgets('writes, changes and deletes a note', (tester) async {
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('نص'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(NoteEditorSheet),
        matching: find.byType(TextField),
      ),
      '  رحلتنا ',
    );
    await tester.tap(find.bySemanticsLabel('أخضر مزرق'));
    await tester.tap(find.text('كبير'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'إضافة'));
    await tester.pumpAndSettle();

    expect(
      stored().content,
      const NoteContent(
        text: 'رحلتنا',
        color: Color(0xFF2F7A68),
        size: NoteSize.large,
      ),
    );

    await tester.tap(find.byTooltip('تعديل النص'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(NoteEditorSheet),
        matching: find.byType(TextField),
      ),
      'رحلتنا إلى البحر',
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(NoteEditorSheet),
        matching: find.widgetWithText(FilledButton, 'حفظ'),
      ),
    );
    await tester.pumpAndSettle();
    expect((stored().content as NoteContent).text, 'رحلتنا إلى البحر');

    await tester.tap(find.byTooltip('حذف العنصر'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    expect(scrapbook.server.of(boardId), isEmpty);
    expect(hub.sentPayloads(LiveEvent.itemRemove), hasLength(1));
  });

  testWidgets('a note has at most 200 characters', (tester) async {
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('نص'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(NoteEditorSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'س' * 250);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text.length, 200);
    expect(find.text('200/200'), findsOneWidget);
  });

  testWidgets('one finger moves an item, and nothing is drawn', (tester) async {
    seedNote();
    await openRoom(tester);
    await arrange(tester);

    final from = onScreen(tester, const Offset(540, 720));
    final to = onScreen(tester, const Offset(740, 520));
    final finger = await tester.startGesture(from);
    await finger.moveTo(Offset.lerp(from, to, 0.5)!);
    await tester.pump();
    expect(hub.sentPayloads(LiveEvent.itemLock), hasLength(1));
    await finger.moveTo(to);
    await finger.up();
    await tester.pumpAndSettle();

    final center = stored().transform.center;
    expect(center.dx, closeTo(740, 1));
    expect(center.dy, closeTo(520, 1));
    expect(hub.sentPayloads(LiveEvent.itemUnlock), hasLength(1));
    final canvas = tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));
    expect(canvas.controller.document.hasUnsaved, isFalse);
  });

  testWidgets('in the drawing mode the same finger draws', (tester) async {
    seedNote();
    await openRoom(tester);
    await tester.dragFrom(
      onScreen(tester, const Offset(540, 720)),
      const Offset(60, 0),
    );
    await tester.pump();
    expect(stored().transform.center, const Offset(540, 720));
    final canvas = tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));
    expect(canvas.controller.document.hasUnsaved, isTrue);
  });

  testWidgets('two fingers make an item larger', (tester) async {
    seedNote();
    await openRoom(tester);
    await arrange(tester);
    final center = onScreen(tester, const Offset(540, 720));
    final a = await tester.startGesture(center - const Offset(10, 0));
    final b = await tester.startGesture(center + const Offset(10, 0));
    await a.moveBy(const Offset(-10, 0));
    await b.moveBy(const Offset(10, 0));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(stored().transform.scale, closeTo(2, 0.05));
  });

  testWidgets('an item held by someone else says by whom', (tester) async {
    seedNote();
    await openRoom(tester);
    await arrange(tester);
    hub.receiveMessage(boardId, 'u2', const ItemLockMessage(_noteId));
    await tester.pump();

    await tester.dragFrom(
      onScreen(tester, const Offset(540, 720)),
      const Offset(60, 0),
    );
    await tester.pump();
    expect(find.text('ليلى يحرّك هذا العنصر الآن.'), findsOneWidget);
    expect(stored().transform.center, const Offset(540, 720));
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('members cannot delete what others added', (tester) async {
    seedNote(author: 'u2');
    boards.members[boardId] = [
      FakeBoardsRepository.member('user-1', 'سارة'),
      FakeBoardsRepository.member('u2', 'ليلى', role: BoardRole.admin),
    ];
    await openRoom(tester);
    await arrange(tester);
    await tester.tapAt(onScreen(tester, const Offset(540, 720)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إحضار إلى الأمام'), findsOneWidget);
    expect(find.byTooltip('حذف العنصر'), findsNothing);
    expect(find.byTooltip('تعديل النص'), findsNothing);
  });

  testWidgets('screen readers find photos and notes', (tester) async {
    final semantics = tester.ensureSemantics();
    seedNote();
    await openRoom(tester);
    expect(find.semantics.byLabel('نص: يوم جميل'), findsOne);
    semantics.dispose();
  });

  testWidgets('leaving while a photo uploads asks first', (tester) async {
    scrapbook.media.uploadGate = Completer<void>();
    await openRoom(tester);
    await arrange(tester);
    await tester.tap(find.text('المعرض'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('جارٍ الإضافة…'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('ما زالت الإضافة جارية'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    scrapbook.media.uploadGate!.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ItemsLayer), findsNothing);
  });

  testWidgets('items that could not be loaded can be retried', (tester) async {
    seedNote();
    scrapbook.server.fetchFailure = BoardFailure.network;
    await openRoom(tester);
    expect(find.text('تعذّر تحميل الصور والنصوص.'), findsOneWidget);
    scrapbook.server.fetchFailure = null;
    await tester.tap(find.text('حاول مرة أخرى'));
    await tester.pumpAndSettle();
    expect(find.text('تعذّر تحميل الصور والنصوص.'), findsNothing);
  });

  testWidgets('leaving the board deletes its photos from the device', (
    tester,
  ) async {
    scrapbook.cache.files['$boardId/x.jpg'] = photoBytes;
    scrapbook.cache.files['other/x.jpg'] = photoBytes;
    await openRoom(tester);
    await tester.tap(find.byTooltip('خيارات اللوحة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مغادرة اللوحة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مغادرة'));
    await tester.pumpAndSettle();
    expect(scrapbook.cache.files.keys, ['other/x.jpg']);
  });

  group('finished', () {
    setUp(() {
      boardId = boards
          .addBoard(
            type: BoardType.scrapbook,
            status: BoardStatus.finished,
            boardMembers: [FakeBoardsRepository.me, laila],
          )
          .id;
    });

    testWidgets('is read-only and can be shared as a picture', (tester) async {
      seedNote();
      await openRoom(tester);
      expect(find.text('صور ونصوص'), findsNothing);
      expect(find.byType(ItemsLayer), findsOneWidget);

      // Rendering needs real time.
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('مشاركة كصورة'));
        // As long as it takes, which is more on a busy computer.
        final waited = Stopwatch()..start();
        while (scrapbook.shared.isEmpty && waited.elapsed.inSeconds < 20) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();
      final picture = img.decodePng(scrapbook.shared.single)!;
      expect((picture.width, picture.height), (1620, 2160));
    });

    testWidgets('is not shared with photos missing', (tester) async {
      const id = '00000000-0000-4000-8000-000000000002';
      scrapbook.server.seed(
        boardId,
        BoardItem(
          id: id,
          authorId: 'u2',
          content: ImageContent(path: '$boardId/$id.jpg', width: 4, height: 3),
          transform: ItemTransform(center: const Offset(540, 720)),
          z: 1,
          version: 1,
        ),
      );
      scrapbook.media.downloadFailures.addAll(
        List.filled(20, BoardFailure.network),
      );
      await openRoom(tester);
      await tester.tap(find.byTooltip('مشاركة كصورة'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('تعذّر تحميل بعض الصور. تحقق من الاتصال وحاول مرة أخرى.'),
        findsOneWidget,
      );
      expect(scrapbook.shared, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
