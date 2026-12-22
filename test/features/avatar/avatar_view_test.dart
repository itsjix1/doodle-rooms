import 'dart:ui' as ui;

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/avatar/rendering/avatar_presets.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/credit_avatars.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _key = ValueKey('picture');

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Center(
      child: RepaintBoundary(
        key: _key,
        child: Material(child: child),
      ),
    ),
  ),
);

/// The colour that [_pump] painted at [x], [y].
Future<Color> _pixel(WidgetTester tester, int x, int y) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  final (data, width) = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return (bytes!, image.width);
  }))!;
  final i = (y * width + x) * 4;
  return Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

Stroke _line(double y, {StrokeTool tool = StrokeTool.pen}) => Stroke(
  id: 'line-$y-$tool',
  tool: tool,
  color: AppColors.ink,
  width: 80,
  points: [100, y, 980, y],
);

void main() {
  testWidgets('without an avatar: the colour and the initial', (tester) async {
    await _pump(
      tester,
      const AvatarView(
        avatar: Avatar.none,
        color: AppColors.pink,
        name: ' ليلى ',
        size: 100,
      ),
    );
    expect(find.text('ل'), findsOneWidget);
    expect(find.byType(AvatarPicture), findsNothing);
    expect(await _pixel(tester, 50, 8), AppColors.pink);
  });

  testWidgets('without a name either: a person', (tester) async {
    await _pump(
      tester,
      const AvatarView(
        avatar: Avatar.none,
        color: AppColors.pink,
        name: '',
        size: 44,
      ),
    );
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
  });

  testWidgets('a preset covers the colour and the initial', (tester) async {
    await _pump(
      tester,
      const AvatarView(
        avatar: Avatar.preset(AvatarPreset.faceSmile),
        color: AppColors.pink,
        name: 'ليلى',
        size: 100,
      ),
    );
    expect(find.text('ل'), findsNothing);
    expect(await _pixel(tester, 50, 8), const Color(0xFFF5B947));
  });

  testWidgets('a drawing lies on the colour, and the eraser shows it again', (
    tester,
  ) async {
    await _pump(
      tester,
      AvatarView(
        avatar: Avatar.drawn([
          _line(300),
          _line(700),
          _line(700, tool: StrokeTool.eraser),
        ]),
        color: AppColors.pink,
        name: 'ليلى',
        size: 108,
      ),
    );
    expect(await _pixel(tester, 54, 30), AppColors.ink);
    expect(await _pixel(tester, 54, 70), AppColors.pink);
    expect(await _pixel(tester, 54, 50), AppColors.pink);
  });

  test('every preset paints its own picture', () async {
    final pictures = <String>{};
    for (final preset in AvatarPreset.values) {
      final recorder = ui.PictureRecorder();
      paintAvatarPreset(Canvas(recorder), preset, 32);
      final image = await recorder.endRecording().toImage(32, 32);
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      // No holes: the colour behind it never shines through.
      for (var i = 3; i < bytes.length; i += 4) {
        expect(bytes[i], 255, reason: preset.id);
      }
      pictures.add(String.fromCharCodes(bytes));
    }
    expect(pictures, hasLength(AvatarPreset.values.length));
  });

  testWidgets('members show their avatar', (tester) async {
    await _pump(
      tester,
      MemberAvatar(
        member: BoardMember(
          userId: 'u2',
          username: 'laila',
          displayName: 'ليلى',
          avatarColor: AppColors.pink,
          avatar: const Avatar.preset(AvatarPreset.owl),
          role: BoardRole.member,
          joinedAt: DateTime(2026),
        ),
      ),
    );
    expect(
      tester.widget<AvatarPicture>(find.byType(AvatarPicture)).avatar.preset,
      AvatarPreset.owl,
    );
  });

  group('the credits of a post', () {
    const avatars = {
      'fox': CreditAvatar(avatar: Avatar.preset(AvatarPreset.fox)),
      'plain': CreditAvatar(),
    };
    const fox = {'avatar': 'fox'};
    Post post(List<Map<String, dynamic>> credits) => Post(
      id: 'p1',
      kind: PostKind.board,
      status: PostStatus.published,
      createdAt: DateTime(2026),
      reactionCount: 0,
      credits: [
        for (final json in credits)
          PostCredit.fromJson(json, (key) => avatars[key]),
      ],
      reactions: const {},
      myReactions: const {},
    );

    testWidgets('show the avatars of shown names only', (tester) async {
      await _pump(
        tester,
        CreditAvatars(
          post: post([
            {'name': 'ana', 'me': false, ...fox},
            {'name': 'omar', 'me': false, 'avatar': 'plain'},
            // A server that says too much is not repeated.
            {'name': null, 'me': false, ...fox},
          ]),
          size: 20,
        ),
      );
      expect(find.byType(AvatarView), findsNWidgets(2));
      expect(find.byType(AvatarPicture), findsOneWidget);
      expect(find.text('o'), findsOneWidget);
    });

    testWidgets('show nothing when every name is hidden', (tester) async {
      await _pump(
        tester,
        CreditAvatars(
          post: post([
            {'name': null, 'me': true, ...fox},
          ]),
          size: 20,
        ),
      );
      expect(find.byType(AvatarView), findsNothing);
      expect(tester.getSize(find.byType(CreditAvatars)), Size.zero);
    });
  });
}
