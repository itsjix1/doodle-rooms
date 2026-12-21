import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_drawing.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_picker_screen.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeAuthRepository repository;

  setUp(() => repository = FakeAuthRepository.signedIn());

  Future<ProviderContainer> open(WidgetTester tester, String route) async {
    final container = await pumpApp(tester, repository: repository);
    await goTo(tester, container, route);
    return container;
  }

  Avatar saved() => repository.profiles['user-1']!.avatar;

  FilledButton saveButton(WidgetTester tester) =>
      tester.widget(find.widgetWithText(FilledButton, 'حفظ'));

  /// The large picture on top of the screen.
  Avatar preview(WidgetTester tester) =>
      tester.widget<AvatarView>(find.byType(AvatarView).first).avatar;

  Future<void> draw(WidgetTester tester, {Offset by = Offset.zero}) async {
    await tester.dragFrom(
      tester.getCenter(find.byType(DrawingCanvas)) + by,
      const Offset(60, 40),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  group('picking', () {
    testWidgets('offers no picture and every preset, by name', (tester) async {
      await open(tester, AppRoutes.avatar);

      expect(
        find.descendant(
          of: find.byType(AvatarGrid),
          matching: find.byType(AvatarView),
        ),
        findsNWidgets(AvatarPreset.values.length + 1),
      );
      expect(find.bySemanticsLabel('حرفي الأول فقط'), findsOneWidget);
      expect(find.bySemanticsLabel('بومة'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
    });

    testWidgets('a tap previews it, saving keeps it', (tester) async {
      final container = await open(tester, AppRoutes.avatar);

      await tester.ensureVisible(find.bySemanticsLabel('بومة'));
      await tester.tap(find.bySemanticsLabel('بومة'));
      await tester.pumpAndSettle();
      expect(preview(tester), const Avatar.preset(AvatarPreset.owl));
      expect(saved(), Avatar.none);

      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved(), const Avatar.preset(AvatarPreset.owl));
      expect(repository.accountCalls, ['avatar animal_owl']);
      expect(currentLocation(container), isNot(AppRoutes.avatar));
    });

    testWidgets('the picture can be taken off again', (tester) async {
      await repository.setAvatar(const Avatar.preset(AvatarPreset.cat));
      await open(tester, AppRoutes.avatar);
      expect(preview(tester), const Avatar.preset(AvatarPreset.cat));

      await tester.tap(find.bySemanticsLabel('حرفي الأول فقط'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved(), Avatar.none);
    });

    testWidgets('a failure keeps the choice', (tester) async {
      repository.accountFailure = AuthFailure.network;
      final container = await open(tester, AppRoutes.avatar);

      await tester.tap(find.bySemanticsLabel('قطة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.avatar);
      expect(preview(tester), const Avatar.preset(AvatarPreset.cat));
      expect(saveButton(tester).onPressed, isNotNull);
      expect(saved(), Avatar.none);
    });
  });

  group('drawing', () {
    testWidgets('draws on a square canvas and saves the drawing', (
      tester,
    ) async {
      final container = await open(tester, AppRoutes.avatar);
      await tapText(tester, 'ارسم صورتك');
      expect(currentLocation(container), AppRoutes.avatarDrawing);
      expect(saveButton(tester).onPressed, isNull);

      await draw(tester);
      expect(saveButton(tester).onPressed, isNotNull);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(repository.accountCalls, ['avatar drawn']);
      final points = saved().strokes.single.points;
      expect(points.every((v) => v >= -40 && v <= 1120), isTrue);
      // Back at the pictures, which show it.
      expect(currentLocation(container), AppRoutes.avatar);
      expect(preview(tester), saved());
      expect(find.text('عدّل رسمتك'), findsOneWidget);
    });

    testWidgets('starts from the current drawing', (tester) async {
      await repository.setAvatar(
        Avatar.drawn([
          Stroke(
            id: 'old',
            tool: StrokeTool.pen,
            color: const Color(0xFF1E1E24),
            width: 8,
            points: [200, 200, 400, 300],
          ),
        ]),
      );
      await open(tester, AppRoutes.avatarDrawing);
      expect(saveButton(tester).onPressed, isNull);

      await draw(tester);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved().strokes, hasLength(2));
      expect(saved().strokes.first.points, [200, 200, 400, 300]);
    });

    testWidgets('asks before losing a drawing', (tester) async {
      final container = await open(tester, AppRoutes.avatar);
      await tapText(tester, 'ارسم صورتك');
      await draw(tester);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('الخروج دون حفظ؟'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.avatar);
      expect(saved(), Avatar.none);
    });

    testWidgets('an unchanged canvas closes right away', (tester) async {
      final container = await open(tester, AppRoutes.avatar);
      await tapText(tester, 'ارسم صورتك');
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.avatar);
    });

    testWidgets('too much detail cannot be saved until some is undone', (
      tester,
    ) async {
      await repository.setAvatar(
        Avatar.drawn([
          for (var i = 0; i < kAvatarMaxStrokes; i++)
            Stroke(
              id: 'dot-$i',
              tool: StrokeTool.pen,
              color: const Color(0xFF1E1E24),
              width: 8,
              points: [i.toDouble(), 5],
            ),
        ]),
      );
      await open(tester, AppRoutes.avatarDrawing);
      await draw(tester);
      expect(find.textContaining('التفاصيل كثيرة'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);

      await tester.tap(find.byIcon(Icons.undo_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('التفاصيل كثيرة'), findsNothing);
    });

    testWidgets('a failure keeps the drawing', (tester) async {
      await open(tester, AppRoutes.avatarDrawing);
      await draw(tester);
      repository.accountFailure = AuthFailure.network;
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved(), Avatar.none);

      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(saved().strokes, hasLength(1));
    });
  });
}
