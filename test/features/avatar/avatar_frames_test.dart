import 'dart:io';
import 'dart:ui' as ui;

import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/avatar/rendering/avatar_frames.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/post_screen.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/pump_app.dart';

const _picture = ValueKey('picture');

AvatarView _avatar(
  String? frame, {
  double size = 100,
  Color color = AppColors.white,
}) => AvatarView(
  avatar: Avatar.none,
  color: color,
  name: '',
  size: size,
  frame: frame,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  AssetBundle? bundle,
}) async {
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: bundle ?? rootBundle,
      child: MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Center(
            child: RepaintBoundary(
              key: _picture,
              child: ColoredBox(
                color: AppColors.white,
                child: Padding(padding: const EdgeInsets.all(40), child: child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// What [_pump] painted, a pixel each: 180 wide for an avatar of 100, whose
/// centre is at 90.
Future<List<Color>> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_picture),
  );
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage();
    return image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  });
  return [
    for (var i = 0; i < data!.lengthInBytes; i += 4)
      Color.fromARGB(
        data.getUint8(i + 3),
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      ),
  ];
}

/// The same but for the rounding of the renderer.
bool _near(Color a, Color b) =>
    (a.r - b.r).abs() < 0.06 &&
    (a.g - b.g).abs() < 0.06 &&
    (a.b - b.b).abs() < 0.06;

/// Counts what is read of the real assets.
class _CountingBundle extends AssetBundle {
  final Map<String, int> loads = {};
  bool broken = false;

  Map<String, int> get frames => {
    for (final MapEntry(:key, :value) in loads.entries)
      if (key.startsWith('assets/frames/')) key: value,
  };

  @override
  Future<ByteData> load(String key) {
    loads[key] = (loads[key] ?? 0) + 1;
    if (broken) throw FlutterError('No asset $key');
    return rootBundle.load(key);
  }

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) => rootBundle.loadStructuredData(key, parser);
}

class _Feed implements CommunityRepository {
  _Feed(this.posts);

  final List<Post> posts;

  @override
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  }) async => after == null ? posts : const [];

  @override
  Future<List<Stroke>> postStrokes(String postId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(AvatarFramePictures.clear);

  test(
    'every frame of the database has a picture, and the other way round',
    () {
      final known = {for (final frame in AvatarFrame.values) frame.id};
      expect(known, {
        for (final reward in Progress.fromJson(
          serverProgressAnswers()['progress'] as Map<String, dynamic>,
        ).rewardsOf(RewardKind.frame))
          reward.id,
      });
      expect(
        {
          for (final file in Directory('assets/frames').listSync())
            file.uri.pathSegments.last,
        },
        {for (final id in known) '$id.svg'},
      );
    },
  );

  testWidgets('each frame is drawn over the edge and beyond, not the middle', (
    tester,
  ) async {
    await _pump(tester, _avatar(null));
    final plain = await _pixels(tester);
    final seen = <String>{};
    for (final frame in AvatarFrame.values) {
      await _pump(tester, _avatar(frame.id));
      final pixels = await _pixels(tester);
      var beyond = 0;
      for (var i = 0; i < pixels.length; i++) {
        if (pixels[i] == plain[i]) continue;
        final from =
            (Offset(i % 180 + 0.5, i ~/ 180 + 0.5) - const Offset(90, 90));
        expect(from.distance, greaterThan(32), reason: frame.id);
        expect(from.dx.abs(), lessThan(73.5), reason: frame.id);
        expect(from.dy.abs(), lessThan(73.5), reason: frame.id);
        if (from.distance > 55) beyond++;
      }
      expect(beyond, greaterThan(500), reason: frame.id);
      seen.add(pixels.join());
    }
    expect(seen, hasLength(AvatarFrame.values.length));
  });

  // The compiler for the assets can drop shapes that are half transparent.
  testWidgets('the blue picnic keeps its checks', (tester) async {
    await _pump(tester, _avatar('frame_confetti', size: 200));
    final pixels = await _pixels(tester);
    int count(int r, int g, int b) => [
      for (final c in pixels)
        if (_near(c, Color.fromARGB(255, r, g, b))) c,
    ].length;
    // The cloth, and 45 % of a darker blue over it.
    expect(count(191, 217, 242), greaterThan(1000));
    expect(count(162, 195, 233), greaterThan(1000));
  });

  testWidgets('frames are not mirrored in Arabic', (tester) async {
    for (final frame in AvatarFrame.values) {
      await _pump(tester, _avatar(frame.id));
      final ltr = await _pixels(tester);
      await _pump(tester, _avatar(frame.id), direction: TextDirection.rtl);
      final rtl = await _pixels(tester);
      final moved = [
        for (final (i, colour) in ltr.indexed)
          if (!_near(colour, rtl[i])) i,
      ];
      expect(moved, isEmpty, reason: frame.id);
    }
  });

  testWidgets('avatars smaller than 32 have none', (tester) async {
    final bundle = _CountingBundle();
    Finder painted() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is AvatarFramePainter,
    );
    for (final size in [20.0, 28.0, 31.9]) {
      await _pump(tester, _avatar('frame_sun', size: size), bundle: bundle);
      expect(painted(), findsNothing);
    }
    expect(bundle.frames, isEmpty);
    await _pump(tester, _avatar('frame_sun', size: 32), bundle: bundle);
    expect(painted(), findsOneWidget);
  });

  testWidgets('an unknown one is no frame, and not an error', (tester) async {
    await _pump(tester, _avatar(null));
    final plain = await _pixels(tester);
    for (final id in ['frame_of_tomorrow', '', 'title_ink', '../frame_sun']) {
      await _pump(tester, _avatar(id));
      expect(await _pixels(tester), plain, reason: id);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a picture that cannot be read is no frame, and is tried again', (
    tester,
  ) async {
    final bundle = _CountingBundle()..broken = true;
    await _pump(tester, _avatar('frame_sun'), bundle: bundle);
    expect(tester.takeException(), isNull);
    expect(AvatarFramePictures.of(AvatarFrame.sun), isNull);
    bundle.broken = false;
    await _pump(tester, const SizedBox(), bundle: bundle);
    await _pump(tester, _avatar('frame_sun'), bundle: bundle);
    expect(AvatarFramePictures.of(AvatarFrame.sun), isNotNull);
  });

  testWidgets('a frame takes no space and no taps', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      GestureDetector(
        onTap: () => taps++,
        child: _avatar('frame_scallop', color: AppColors.pink),
      ),
    );
    final rect = tester.getRect(find.byType(AvatarView));
    expect(rect.size, const Size.square(100));
    await tester.tapAt(rect.centerRight + const Offset(8, 0));
    await tester.tapAt(rect.topCenter - const Offset(0, 8));
    expect(taps, 0);
    await tester.tapAt(rect.centerRight - const Offset(4, 0));
    expect(taps, 1);
  });

  testWidgets('a long list reads each picture once', (tester) async {
    final bundle = _CountingBundle();
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: MaterialApp(
          home: ListView.builder(
            itemCount: 220,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: _avatar(
                  AvatarFrame.values[i % AvatarFrame.values.length].id,
                  size: 44,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (final by in [-3000.0, -3000.0, 6000.0]) {
      await tester.fling(find.byType(ListView), Offset(0, by), 4000);
      await tester.pumpAndSettle();
    }
    expect(bundle.frames, {
      for (final frame in AvatarFrame.values) frame.asset: 1,
    });
  });

  testWidgets('the community builds each picture once', (tester) async {
    final bundle = _CountingBundle();
    final posts = [
      for (var i = 0; i < 33; i++)
        Post(
          id: 'p$i',
          kind: PostKind.board,
          status: PostStatus.published,
          createdAt: DateTime(2026, 12, 23),
          reactionCount: 0,
          credits: [
            for (var n = 0; n < 2; n++)
              PostCredit(
                name: 'Artist $i $n',
                frame:
                    AvatarFrame.values[(i + n) % AvatarFrame.values.length].id,
              ),
          ],
          reactions: const {},
          myReactions: const {},
        ),
    ];
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository(),
      communityRepository: _Feed(posts),
      locale: const Locale('en'),
    );
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: UncontrolledProviderScope(
          container: container,
          child: const DoodleRoomsApp(),
        ),
      ),
    );
    await goTo(tester, container, AppRoutes.community);
    expect(find.byType(PostCard), findsWidgets);
    // The avatars on the cards are too small for frames.
    expect(bundle.frames, isEmpty);

    // Their own pages show them; each frame is on two of these.
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byType(PostThumbnail).at(i));
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is CustomPaint && w.foregroundPainter is AvatarFramePainter,
          ),
          findsNWidgets(2),
        );
        Navigator.of(tester.element(find.byType(PostScreen))).pop();
        await tester.pumpAndSettle();
      }
    }
    expect(bundle.frames, hasLength(5));
    expect(bundle.frames.values, everyElement(1));
  });
}
