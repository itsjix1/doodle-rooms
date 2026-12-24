import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_controller.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_shape.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/presentation/canvas_tools.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/canvas/presentation/shape_panel.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_font.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  setUpAll(loadAppFont);

  late FakeStrokesRepository strokes;
  late String boardId;

  Future<CanvasController> openRoom(
    WidgetTester tester, {
    String language = 'en',
    double textScale = 1,
    double width = 360,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final boards = FakeBoardsRepository();
    boardId = boards.addBoard().id;
    strokes = FakeStrokesRepository();
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      boards: boards,
      strokes: strokes,
      locale: Locale(language),
    );
    tester.view.physicalSize = Size(width * 3, 2400);
    unawaited(
      container.read(routerProvider).push(AppRoutes.boardPath(boardId)),
    );
    await tester.pumpAndSettle();
    return tester.widget<CanvasTools>(find.byType(CanvasTools)).controller;
  }

  Finder shapesButton() => find.bySemanticsLabel(RegExp('^(Shapes|أشكال)'));

  Finder inBar(Finder finder) =>
      find.descendant(of: find.byType(DrawingToolbar), matching: finder);

  for (final language in ['en', 'ar']) {
    for (final scale in [1.0, 1.1, 1.3, 2.0]) {
      for (final width in [360.0, 412.0]) {
        testWidgets('fits a $width wide phone, $language, text x$scale', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          await openRoom(
            tester,
            language: language,
            textScale: scale,
            width: width,
          );
          expect(tester.takeException(), isNull);
          final screen = Offset.zero & Size(width, 800);
          final buttons = inBar(find.byType(IconButton)).evaluate().isEmpty
              ? inBar(find.byType(InkWell))
              : inBar(find.byType(IconButton));
          expect(buttons, findsNWidgets(7));
          var right = double.negativeInfinity;
          final rects = [
            for (final e in buttons.evaluate())
              tester.getRect(find.byWidget(e.widget)),
          ]..sort((a, b) => a.left.compareTo(b.left));
          for (final rect in rects) {
            expect(rect.width, greaterThanOrEqualTo(44));
            expect(rect.height, greaterThanOrEqualTo(44));
            expect(rect.left, greaterThanOrEqualTo(right - 0.01));
            expect(screen.contains(rect.topLeft), isTrue);
            expect(screen.contains(rect.bottomRight), isTrue);
            right = rect.right;
          }
          if (width == 412) expect(rects.first.width, 48);

          await tester.tap(shapesButton());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final panel = tester.getRect(find.byType(ShapePanel));
          final bar = tester.getRect(find.byType(DrawingToolbar));
          expect(panel.left, greaterThanOrEqualTo(0));
          expect(panel.right, lessThanOrEqualTo(width));
          expect(panel.top, greaterThan(0));
          expect(panel.bottom, lessThan(bar.top + 10));

          // All ten can be reached, and say what they are.
          for (final shape in [null, ...CanvasShape.values]) {
            final cell = find.byKey(ValueKey<CanvasShape?>(shape));
            await tester.ensureVisible(cell);
            await tester.pumpAndSettle();
            final rect = tester.getRect(cell);
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(panel.contains(rect.center), isTrue, reason: '$shape');
            expect(tester.getSemantics(cell).label, isNotEmpty);
            // No line ends in the middle of a word.
            final text = tester.renderObject<RenderParagraph>(
              find.descendant(of: cell, matching: find.byType(RichText)),
            );
            expect(text.didExceedMaxLines, isFalse, reason: '$shape');
            expect(
              text.getMinIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(text.constraints.maxWidth),
              reason: '$shape',
            );
          }
          semantics.dispose();
        });
      }
    }
  }

  testWidgets('a shape is picked, drawn, saved, and left again', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final canvas = await openRoom(tester);
    canvas.setBrush('brush_dip');
    await tester.pump();
    Future<void> pick(String name) async {
      await tester.tap(shapesButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(find.byType(ShapePanel), findsNothing);
    }

    Future<void> draw() async {
      await tester.dragFrom(
        tester.getCenter(find.byType(DrawingCanvas)) - const Offset(60, 60),
        const Offset(100, 80),
      );
      await tester.pump();
    }

    expect(find.byIcon(Icons.category_outlined), findsOneWidget);
    await pick('Speech bubble');
    expect(canvas.shape, CanvasShape.bubble);
    expect(find.byIcon(Icons.category_outlined), findsNothing);
    expect(find.bySemanticsLabel('Shapes, Speech bubble'), findsOneWidget);
    await draw();
    await draw();
    expect(canvas.document.unsaved.map((s) => s.shape), [true, true]);

    // It is said to be in use, but not with the eraser.
    bool isOn() => tester
        .getSemantics(shapesButton())
        .flagsCollection
        .isSelected
        .toBoolOrNull()!;
    expect(isOn(), isTrue);
    canvas.setTool(StrokeTool.eraser);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Shapes, Speech bubble'), findsOneWidget);
    expect(isOn(), isFalse);

    await pick('Freehand');
    expect(find.byIcon(Icons.category_outlined), findsOneWidget);
    await draw();
    final last = canvas.document.unsaved.last;
    expect((last.tool, last.shape), (StrokeTool.pen, false));
    expect(last.brush, 'brush_dip');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      [for (final s in strokes.saved(boardId)) s.shape],
      [true, true, false],
    );
    semantics.dispose();
  });

  testWidgets('a tap elsewhere closes the panel', (tester) async {
    final canvas = await openRoom(tester);
    await tester.tap(shapesButton());
    await tester.pumpAndSettle();
    expect(find.byType(ShapePanel), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(find.byType(DrawingCanvas)));
    await tester.pumpAndSettle();
    expect(find.byType(ShapePanel), findsNothing);
    expect(canvas.shape, isNull);
  });

  testWidgets('guests have shapes', (tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository(),
      locale: const Locale('en'),
    );
    await goTo(tester, container, AppRoutes.practice);
    expect(shapesButton(), findsOneWidget);
  });

  testWidgets('a drawn avatar has no shapes', (tester) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      locale: const Locale('en'),
    );
    await goTo(tester, container, AppRoutes.avatarDrawing);
    expect(find.byType(CanvasTools), findsOneWidget);
    expect(shapesButton(), findsNothing);
  });
}
