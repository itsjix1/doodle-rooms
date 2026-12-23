import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/avatar/rendering/avatar_frames.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/canvas/presentation/brush_preview.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/community_messages.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/features/progress/presentation/member_profile_sheet.dart';
import 'package:doodle_rooms/features/progress/presentation/widgets/progress_widgets.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProgressRepository progress;

  setUp(() => progress = FakeProgressRepository());

  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    Locale locale = const Locale('en'),
    FakeBoardsRepository? boards,
  }) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository.signedIn(),
      progress: progress,
      boards: boards,
      locale: locale,
    );
    await goTo(tester, container, route);
    return container;
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );

  group('achievements', () {
    testWidgets('show the level and how far each one is', (tester) async {
      await open(tester, AppRoutes.achievements);
      expect(find.text('Level 3'), findsOneWidget);
      expect(find.text('205 / 260 XP'), findsOneWidget);
      expect(find.text('55 XP to level 4'), findsOneWidget);
      expect(find.text('3 of 19 unlocked'), findsOneWidget);
      expect(find.text('First board together'), findsOneWidget);
      expect(find.text('4 / 10'), findsOneWidget);
      expect(find.text('Reward: Almond blossom'), findsOneWidget);
      await scrollTo(tester, find.text('Level ten'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('in Arabic', (tester) async {
      await open(tester, AppRoutes.achievements, locale: const Locale('ar'));
      expect(find.text('المستوى 3'), findsOneWidget);
      expect(find.text('أول لوحة معاً'), findsOneWidget);
      expect(find.text('المكافأة: زهر اللوز'), findsOneWidget);
    });

    testWidgets('an unlocked one can be pinned to the profile', (tester) async {
      await open(tester, AppRoutes.achievements);
      // A locked one cannot.
      expect(
        find.byTooltip('Show Ten boards together on your profile'),
        findsNothing,
      );
      await tester.tap(
        find.byTooltip('Show First board together on your profile'),
      );
      await tester.pumpAndSettle();
      expect(progress.changes, ['showcase [boards_1]']);
      await tester.tap(
        find.byTooltip('Take First board together off your profile'),
      );
      await tester.pumpAndSettle();
      expect(progress.changes.last, 'showcase []');
    });

    testWidgets('a fourth one is refused with a reason', (tester) async {
      progress.json['showcase'] = ['rounds_1', 'photos_5', 'level_5'];
      await open(tester, AppRoutes.achievements);
      await tester.tap(
        find.byTooltip('Show First board together on your profile'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your profile can show 3 achievements'),
        findsOneWidget,
      );
    });

    testWidgets('an error has a retry button', (tester) async {
      progress.failure = BoardFailure.network;
      await open(tester, AppRoutes.achievements);
      expect(find.text("Couldn't load your progress"), findsOneWidget);
      progress.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Level 3'), findsOneWidget);
    });
  });

  group('rewards', () {
    testWidgets('locked ones say how to unlock them and cannot be worn', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, AppRoutes.rewards);
      expect(find.text('Reach level 4'), findsOneWidget);
      expect(find.text('Achievement: Ten boards together'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Shooting stars, locked. Reach level 4'),
        findsOneWidget,
      );
      await tester.tap(find.text('Shooting stars'));
      await tester.pumpAndSettle();
      expect(progress.changes, isEmpty);
      semantics.dispose();
    });

    testWidgets('a frame and a title are put on and taken off', (tester) async {
      progress.unlockReward('frame_pencil');
      await open(tester, AppRoutes.rewards);
      await tester.tap(find.text('Shooting stars'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('First Spark'));
      await tester.tap(find.text('First Spark'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No title'));
      await tester.pumpAndSettle();
      expect(progress.changes, [
        'equip frame frame_pencil',
        'equip title title_company',
        'equip title null',
      ]);
    });

    testWidgets('frames are shown large, around the own picture', (
      tester,
    ) async {
      progress.unlockReward('frame_dots');
      await open(tester, AppRoutes.rewards);
      Finder tile(String id) => find.byKey(ValueKey(id));
      for (final (id, opacity) in [
        ('frame_pencil', 0.4),
        ('frame_dots', 1.0),
      ]) {
        final view = tester.widget<AvatarView>(
          find.descendant(of: tile(id), matching: find.byType(AvatarView)),
        );
        expect([view.frame, view.name], [id, 'سارة']);
        expect(view.size, greaterThanOrEqualTo(80));
        expect(
          tester
              .widget<Opacity>(
                find.descendant(of: tile(id), matching: find.byType(Opacity)),
              )
              .opacity,
          opacity,
        );
      }
    });

    testWidgets('brushes are shown as they draw, with how to unlock them', (
      tester,
    ) async {
      progress.unlockReward('brush_dip');
      await open(tester, AppRoutes.rewards);
      for (final (id, name, opacity, unlock) in [
        ('brush_dip', 'Dip pen', 1.0, null),
        ('brush_pencil', 'Pencil', 0.4, 'Reach level 5'),
        ('brush_dip_soft', 'Soft dip pen', 0.4, 'Achievement: Ten rounds'),
        ('brush_spray', 'Airbrush', 0.4, 'Reach level 8'),
        ('brush_stars', 'Stars', 0.4, 'Reach level 12'),
      ]) {
        final tile = find.byKey(ValueKey(id));
        await scrollTo(tester, tile);
        Finder inTile(Finder finder) =>
            find.descendant(of: tile, matching: finder);
        expect(
          tester.widget<BrushPreview>(inTile(find.byType(BrushPreview))).brush,
          id,
        );
        expect(inTile(find.text(name)), findsOneWidget);
        expect(
          tester.widget<Opacity>(inTile(find.byType(Opacity))).opacity,
          opacity,
        );
        if (unlock != null) expect(inTile(find.text(unlock)), findsOneWidget);
      }
    });

    testWidgets('a refusal says why and changes nothing', (tester) async {
      progress.unlockReward('frame_pencil');
      await open(tester, AppRoutes.rewards);
      progress.failure = BoardFailure.rewardLocked;
      await tester.tap(find.text('Shooting stars'));
      await tester.pumpAndSettle();
      expect(find.text("You haven't unlocked this yet."), findsOneWidget);
      expect(progress.json['frame'], isNull);
    });

    testWidgets('fits large text in Arabic', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, AppRoutes.rewards, locale: const Locale('ar'));
      await scrollTo(tester, find.text('نجوم'));
      expect(tester.takeException(), isNull);
    });
  });

  group('the profile', () {
    testWidgets('has the level, the picked achievements and the way to both', (
      tester,
    ) async {
      progress.json['showcase'] = ['rounds_1'];
      await open(tester, AppRoutes.profile);
      expect(find.byType(ProgressCard), findsOneWidget);
      expect(find.text('Level 3'), findsOneWidget);
      expect(find.text('First challenge'), findsOneWidget);
      await tester.tap(find.text('Rewards'));
      await tester.pumpAndSettle();
      expect(find.text('Picture frames'), findsOneWidget);
    });

    testWidgets('is not asked for by guests', (tester) async {
      final container = await pumpApp(
        tester,
        repository: FakeAuthRepository(),
        progress: progress,
      );
      await goTo(tester, container, AppRoutes.profile);
      expect(progress.calls, isEmpty);
      expect(find.byType(ProgressCard), findsNothing);
    });

    testWidgets('of a member opens from the room', (tester) async {
      final boards = FakeBoardsRepository();
      final board = boards.addBoard();
      await open(tester, AppRoutes.boardPath(board.id), boards: boards);
      await tester.tap(find.byType(MemberAvatar).first);
      await tester.pumpAndSettle();
      final sheet = find.byType(PersonProfile);
      expect(sheet, findsOneWidget);
      for (final text in ['First Spark', 'Level 3', 'First board together']) {
        expect(
          find.descendant(of: sheet, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(progress.calls.last, startsWith('profile '));
    });
  });

  group('next to names', () {
    Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Center(child: SizedBox(width: 180, child: child)),
        ),
      ),
    );

    Post post(List<PostCredit> credits) => Post(
      id: 'p',
      kind: PostKind.board,
      status: PostStatus.published,
      createdAt: DateTime(2026, 12, 22),
      reactionCount: 0,
      credits: credits,
      reactions: const {},
      myReactions: const {},
    );
    const sara = PostCredit(
      name: 'Sara',
      frame: 'frame_sun',
      title: 'title_ink',
    );

    testWidgets('a credit with a name shows the frame and the title', (
      tester,
    ) async {
      await pump(tester, PostCard(post: post([sara, const PostCredit()])));
      expect(find.text('Reign of Ink'), findsOneWidget);
      expect(
        tester.widget<AvatarView>(find.byType(AvatarView)).frame,
        'frame_sun',
      );
    });

    testWidgets('a credit without one shows neither', (tester) async {
      await pump(tester, PostCard(post: post([const PostCredit()])));
      expect(find.byType(AvatarView), findsNothing);
      expect(
        find.byType(CustomPaint).evaluate().where((e) {
          final painter = (e.widget as CustomPaint).foregroundPainter;
          return painter is AvatarFramePainter;
        }),
        isEmpty,
      );
    });

    test('with several artists the title says whose it is', () {
      final l10n = AppLocalizationsEn();
      expect(l10n.titlesOf(post([sara])), 'Reign of Ink');
      expect(
        l10n.titlesOf(post([sara, const PostCredit(name: 'Omar')])),
        'Sara: Reign of Ink',
      );
      expect(l10n.titlesOf(post([const PostCredit(name: 'Omar')])), isNull);
    });

    testWidgets('the member avatar has the frame', (tester) async {
      final member = BoardMember(
        userId: 'u',
        role: BoardRole.member,
        joinedAt: DateTime(2026),
        username: 'sara',
        displayName: 'Sara',
        avatarColor: AppColors.pink,
        frame: 'frame_dots',
      );
      await pump(tester, MemberAvatar(member: member));
      expect(
        tester.widget<AvatarView>(find.byType(AvatarView)).frame,
        'frame_dots',
      );
    });
  });
}
