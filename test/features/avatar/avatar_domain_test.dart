import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_drawing.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/canvas/domain/canvas_space.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:flutter_test/flutter_test.dart';

Stroke _stroke(
  List<double> points, {
  StrokeTool tool = StrokeTool.pen,
  double width = 8,
}) => Stroke(
  id: 's',
  tool: tool,
  color: AppColors.ink,
  width: width,
  points: points,
);

/// A line that cannot be simplified.
List<double> _zigzag(int points) => [
  for (var i = 0; i < points; i++) ...[
    (i * 37 % 1000).toDouble(),
    i.isEven ? 100.0 : 900.0,
  ],
];

void main() {
  test('the presets are those of the server', () {
    final sql = File('supabase/migrations/20261222200000_avatars.sql')
        .readAsStringSync();
    final list = RegExp(
      r'function public\.avatar_preset_ids\(\).*?array\[(.*?)\]',
      dotAll: true,
    ).firstMatch(sql)!.group(1)!;
    final ids = [
      for (final match in RegExp("'([a-z_]+)'").allMatches(list))
        match.group(1),
    ];
    expect(AvatarPreset.values.map((p) => p.id), ids);
    expect(ids, hasLength(24));
  });

  group('Avatar.fromJson', () {
    final drawing = {
      'avatar_kind': 'drawn',
      'avatar_strokes': [
        {
          'tool': 'pen',
          'color': '#1E1E24',
          'width': 8,
          'points': [1, 2, 3.5, 4],
        },
        {
          'tool': 'eraser',
          'width': 20,
          'points': [5, 5],
        },
      ],
    };

    test('reads a preset and a drawing', () {
      expect(
        Avatar.fromJson(const {
          'avatar_kind': 'preset',
          'avatar_preset': 'animal_fox',
        }),
        const Avatar.preset(AvatarPreset.fox),
      );
      final drawn = Avatar.fromJson(drawing);
      expect(drawn.kind, AvatarKind.drawn);
      expect(drawn.strokes.map((s) => s.tool), [
        StrokeTool.pen,
        StrokeTool.eraser,
      ]);
      expect(drawn.strokes.first.points, [1, 2, 3.5, 4]);
      expect(drawn.strokes.map((s) => s.id).toSet(), hasLength(2));
      expect(drawn, Avatar.fromJson(drawing));
    });

    test('anything it cannot show is no avatar', () {
      for (final json in <Map<String, dynamic>>[
        // A server without avatars.
        {},
        {'avatar_kind': 'none'},
        // A newer version of the app.
        {'avatar_kind': 'hologram'},
        {'avatar_kind': 'preset', 'avatar_preset': 'animal_dragon'},
        {'avatar_kind': 'preset'},
        // Broken drawings.
        {'avatar_kind': 'drawn'},
        {'avatar_kind': 'drawn', 'avatar_strokes': <Object>[]},
        {'avatar_kind': 'drawn', 'avatar_strokes': 'scribble'},
        {
          'avatar_kind': 'drawn',
          'avatar_strokes': [1],
        },
        {
          'avatar_kind': 'drawn',
          'avatar_strokes': [
            {
              'tool': 'pen',
              'color': '#1E1E24',
              'width': 8,
              'points': [1, 2, 3],
            },
          ],
        },
        {
          'avatar_kind': 'drawn',
          'avatar_strokes': [
            {
              'tool': 'spray',
              'color': '#1E1E24',
              'width': 8,
              'points': [1, 2],
            },
          ],
        },
      ]) {
        expect(Avatar.fromJson(json), Avatar.none, reason: '$json');
      }
    });

    test('profiles and members carry it, and keep the colour', () {
      const row = {
        'id': 'u1',
        'user_id': 'u1',
        'username': 'sara',
        'display_name': 'Sara',
        'avatar_color': '#F07C9B',
        'role': 'member',
        'joined_at': '2026-12-22T10:00:00Z',
        'avatar_kind': 'preset',
        'avatar_preset': 'shape_sun',
      };
      const sun = Avatar.preset(AvatarPreset.sun);
      expect(Profile.fromJson(row).avatar, sun);
      expect(Profile.fromJson(row).avatarColor, AppColors.pink);
      expect(BoardMember.fromJson(row).avatar, sun);
      expect(BoardMember.fromJson(row).avatarColor, AppColors.pink);
    });
  });

  group('AvatarDrawing', () {
    test('keeps the shape of a line with fewer, whole points', () {
      final wobbly = [
        for (var x = 0; x <= 500; x += 5) ...[
          x.toDouble(),
          300 + math.sin(x) * 0.8,
        ],
      ];
      final stroke = AvatarDrawing([_stroke(wobbly)]).strokes.single;
      expect(stroke.pointCount, lessThan(10));
      expect(stroke.points.first, 0);
      expect(stroke.points[stroke.points.length - 2], 500);
      expect(stroke.points.every((v) => v == v.roundToDouble()), isTrue);
    });

    test('keeps a dot', () {
      expect(
        AvatarDrawing([
          _stroke([10.2, 20.7]),
        ]).strokes.single.points,
        [10, 21],
      );
    });

    test('writes exactly the fields of the server', () {
      final json = avatarStrokesToJson([
        _stroke([1, 2, 3, 4], width: 7.5),
        _stroke([5, 6], tool: StrokeTool.eraser),
      ]);
      expect(
        jsonEncode(json),
        jsonEncode([
          {
            'tool': 'pen',
            'color': '#1E1E24',
            'width': 7.5,
            'points': [1, 2, 3, 4],
          },
          {
            'tool': 'eraser',
            'width': 8,
            'points': [5, 6],
          },
        ]),
      );
    });

    test('survives the way to the server and back', () {
      final drawing = AvatarDrawing([_stroke(_zigzag(20))]);
      final back = Avatar.fromJson({
        'avatar_kind': 'drawn',
        'avatar_strokes': jsonDecode(
          jsonEncode(avatarStrokesToJson(drawing.strokes)),
        ),
      });
      expect(back.strokes.single.points, drawing.strokes.single.points);
      // Saving it again without a change does not wear it down.
      expect(
        AvatarDrawing(back.strokes).strokes.single.points,
        drawing.strokes.single.points,
      );
    });

    test('measures the size like the server', () {
      // select octet_length('[{"tool": ... }]'::jsonb::text)
      const text =
          '[{"tool": "pen", "color": "#1E1E24", "width": 8, '
          '"points": [1, 2, 3, 4]}]';
      expect(
        avatarBytes([
          _stroke([1, 2, 3, 4]),
        ]),
        text.length,
      );
    });

    test('knows each limit', () {
      expect(AvatarDrawing(const []).fits, isTrue);
      final dots = [
        for (var i = 0; i < 201; i++) _stroke([i.toDouble(), 5]),
      ];
      expect(AvatarDrawing(dots.take(200)).fits, isTrue);
      expect(AvatarDrawing(dots).fits, isFalse);

      expect(AvatarDrawing([_stroke(_zigzag(1900))]).fits, isTrue);
      expect(AvatarDrawing([_stroke(_zigzag(2001))]).fits, isFalse);
    });
  });

  test('the canvas of an avatar is square', () {
    final paper = CanvasViewport(
      size: const Size(360, 500),
      canvasSize: kAvatarCanvas,
    ).canvasRect;
    expect(paper.width, closeTo(paper.height, 0.001));
  });
}
