import 'dart:async';

import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/core/widgets/circle_icon_button.dart';
import 'package:doodle_rooms/features/account/presentation/account_screen.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/avatar/rendering/avatar_frames.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/presentation/board_room_screen.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/member_avatar.dart';
import 'package:doodle_rooms/features/boards/presentation/widgets/members_sheet.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/canvas/presentation/drawing_canvas.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/community_screen.dart';
import 'package:doodle_rooms/features/community/presentation/post_screen.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/post_card.dart';
import 'package:doodle_rooms/features/friends/domain/friends.dart';
import 'package:doodle_rooms/features/friends/presentation/friend_search_view.dart';
import 'package:doodle_rooms/features/friends/presentation/friends_screen.dart';
import 'package:doodle_rooms/features/friends/presentation/invite_friends_sheet.dart';
import 'package:doodle_rooms/features/home/presentation/home_screen.dart';
import 'package:doodle_rooms/features/profile/presentation/profile_screen.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';
import 'package:doodle_rooms/features/progress/presentation/member_profile_sheet.dart';
import 'package:doodle_rooms/features/progress/presentation/rewards_screen.dart';
import 'package:doodle_rooms/features/voice/presentation/speaking_ring.dart';
import 'package:doodle_rooms/features/voice/presentation/voice_panel.dart';
import 'package:doodle_rooms/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_font.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_boards_repository.dart';
import '../../helpers/fake_friends.dart';
import '../../helpers/fake_progress.dart';
import '../../helpers/fake_realtime.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

/// Long enough to use up any row.
const _names = [
  'سارة بنت عبد الرحمن الأندلسي',
  'Laila Alexandra Montgomery',
  'عمر عبد العزيز المنصوري',
  'Maximilian Featherstone',
];

BoardMember _member(int i, {required String userId}) => BoardMember(
  userId: userId,
  role: i < 2 ? BoardRole.admin : BoardRole.member,
  joinedAt: DateTime.now().subtract(Duration(minutes: 60 - i)),
  username: 'user_$i',
  displayName: _names[i],
  avatarColor: AppColors.mustard,
  frame: AvatarFrame.values[(i * 3 + 5) % AvatarFrame.values.length].id,
  title: 'title_gallery',
);

final _members = [
  _member(0, userId: 'user-1'),
  for (var i = 1; i < 4; i++) _member(i, userId: 'u${i + 1}'),
];

Rect _rectOf(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

bool _hasFrame(AvatarView view) =>
    AvatarFrame.shown(view.frame, view.size) != null;

class _Feed implements CommunityRepository {
  @override
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  }) async => [
    for (var i = 1; i <= 4; i++)
      Post(
        id: 'p$i',
        kind: PostKind.board,
        status: PostStatus.published,
        createdAt: DateTime(2026, 12, 23),
        reactionCount: 0,
        credits: [
          for (final member in _members.take(i))
            PostCredit(name: member.displayName, frame: member.frame),
        ],
        reactions: const {},
        myReactions: const {},
      ),
  ];

  @override
  Future<List<Stroke>> postStrokes(String postId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every place that shows avatars, with frames on all of them, on a screen of
/// 360 x 800. A frame that is cut off, or lies on a text, a button or the face
/// of someone else, fails; so does a row that overflows.
void main() {
  late FakeAuthRepository auth;
  late FakeBoardsRepository boards;
  late FakeFriendsRepository friends;
  late FakeRealtimeHub hub;
  late FakeVoice voice;

  setUpAll(loadAppFont);

  setUp(() {
    AvatarFramePictures.clear();
    auth = FakeAuthRepository(
      signedInUserId: 'user-1',
      profile: Profile(
        id: 'user-1',
        username: 'sara',
        displayName: _names.first,
        avatarColor: AppColors.lavender,
        discoverable: false,
        frame: 'frame_sun',
        title: 'title_ink',
      ),
    );
    boards = FakeBoardsRepository();
    friends = FakeFriendsRepository();
    hub = FakeRealtimeHub();
    voice = FakeVoice();
  });

  /// Looks at the framed avatars in [place], which has [count] of them.
  void expectFramesFit(WidgetTester tester, Type place, int count) {
    expect(tester.takeException(), isNull);
    expect(tester.view.physicalSize.width / tester.view.devicePixelRatio, 360);
    Finder within(Finder finder) =>
        find.descendant(of: find.byType(place), matching: finder);

    final framed = [
      for (final element in within(find.byType(AvatarView)).evaluate())
        if (_hasFrame(element.widget as AvatarView)) element,
    ];
    expect(framed, hasLength(count), reason: '$place');

    final problems = <String>[];
    final circles = [for (final element in framed) _rectOf(element)];
    for (final (index, element) in framed.indexed) {
      final avatar = circles[index];
      final reach = avatarFrameReach(avatar.width);
      final frame = avatar.inflate(reach);
      final radius = frame.width / 2;
      final who = '$place ${(element.widget as AvatarView).frame} at $avatar';
      expect(
        find
            .descendant(
              of: find.byWidget(element.widget),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.foregroundPainter is AvatarFramePainter,
              ),
            )
            .evaluate(),
        hasLength(1),
        reason: who,
      );

      if (frame.left < 0 || frame.right > 360 || frame.top < 0) {
        problems.add('$who leaves the screen');
      }

      // Cut off by a clip around it; what is left to scroll to does not count.
      RenderObject child = element.renderObject!;
      var scrolls = false;
      for (
        RenderObject? parent = child.parent;
        parent != null;
        child = parent, parent = parent.parent
      ) {
        if (parent.describeApproximatePaintClip(child) case final clip?) {
          final shown = MatrixUtils.transformRect(
            parent.getTransformTo(null),
            clip,
          ).inflate(0.1);
          scrolls = scrolls || '${parent.runtimeType}'.contains('Viewport');
          if (frame.left < shown.left ||
              frame.right > shown.right ||
              frame.top < shown.top ||
              (!scrolls && frame.bottom > shown.bottom)) {
            problems.add('$who is cut off by $shown of ${parent.runtimeType}');
          }
        }
      }

      double distance(Rect rect) {
        final center = frame.center;
        final nearest = Offset(
          center.dx.clamp(rect.left, rect.right),
          center.dy.clamp(rect.top, rect.bottom),
        );
        return (center - nearest).distance;
      }

      // Texts, and icons, which are texts too.
      for (final text in within(find.byType(RichText)).evaluate()) {
        var inAvatar = false;
        text.visitAncestorElements((ancestor) {
          inAvatar =
              ancestor.widget is AvatarView || ancestor.widget is MemberAvatar;
          return !inAvatar && ancestor.widget.runtimeType != place;
        });
        if (inAvatar) continue;
        final paragraph = text.renderObject! as RenderParagraph;
        final length = paragraph.text.toPlainText().length;
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: length),
        )) {
          final rect = MatrixUtils.transformRect(
            paragraph.getTransformTo(null),
            box.toRect().intersect(Offset.zero & paragraph.size),
          );
          if (rect.width > 0 && distance(rect) < radius - 0.1) {
            problems.add('$who covers "${paragraph.text.toPlainText()}" $rect');
          }
        }
      }

      for (final button in [
        ...within(
          find.descendant(
            of: find.bySubtype<ButtonStyleButton>(),
            matching: find.byType(Material),
          ),
        ).evaluate(),
        ...within(find.byType(CircleIconButton)).evaluate(),
      ]) {
        // A text button has no edge that could be covered.
        if (button.findAncestorWidgetOfExactType<TextButton>() != null) {
          continue;
        }
        final rect = _rectOf(button);
        if (distance(rect) < radius - 0.1) {
          problems.add('$who covers a button at $rect');
        }
      }

      for (final (other, circle) in circles.indexed) {
        if (other == index) continue;
        final gap =
            (circle.center - avatar.center).distance -
            radius -
            circle.width / 2;
        if (gap < -0.1) problems.add('$who covers the avatar at $circle');
      }
    }
    expect(problems, isEmpty);
  }

  for (final language in ['ar', 'en']) {
    group('in $language', () {
      final l10n = lookupAppLocalizations(Locale(language));

      Future<ProviderContainer> open(
        WidgetTester tester,
        String location,
      ) async {
        final container = await pumpApp(
          tester,
          repository: auth,
          boards: boards,
          friends: friends,
          realtime: hub,
          voice: voice,
          progress: FakeProgressRepository()
            ..json['frame'] = 'frame_sun'
            ..profiles['u2'] = const ProfileShowcase(
              level: LevelInfo(level: 1, xp: 0, levelXp: 0, nextLevelXp: 50),
              frame: 'frame_roses',
            ),
          communityRepository: _Feed(),
          locale: Locale(language),
        );
        await goTo(tester, container, location);
        return container;
      }

      /// A live board of four, two of them in the room.
      Future<String> openRoom(
        WidgetTester tester, {
        bool votes = false,
        BoardVisibility visibility = BoardVisibility.private,
        bool deletion = false,
      }) async {
        final board = boards.addBoard(
          visibility: visibility,
          boardMembers: _members,
        );
        if (votes) boards.votes[board.id] = {'u2'};
        if (deletion) boards.askDeletion(board.id, 'u2');
        final container = await open(tester, AppRoutes.home);
        unawaited(
          container.read(routerProvider).push(AppRoutes.boardPath(board.id)),
        );
        await tester.pumpAndSettle();
        hub.setRemotePresence(board.id, [
          {
            'user_id': 'u2',
            'display_name': _names[1],
            'avatar_color': '#F07C9B',
          },
        ]);
        await tester.pumpAndSettle();
        return board.id;
      }

      Future<void> joinVoice(WidgetTester tester) async {
        await tester.tap(
          find
              .byWidgetPredicate(
                (w) =>
                    w is IconButton && w.tooltip == l10n.voiceJoin ||
                    w is Text && w.data == l10n.voiceJoin,
              )
              .first,
        );
        await tester.pumpAndSettle();
      }

      Future<void> openMenu(WidgetTester tester, String item) async {
        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text(item));
        await tester.pumpAndSettle();
      }

      testWidgets('home', (tester) async {
        await open(tester, AppRoutes.home);
        expectFramesFit(tester, HomeScreen, 1);
      });

      testWidgets('profile', (tester) async {
        await open(tester, AppRoutes.profile);
        expectFramesFit(tester, ProfileScreen, 1);
      });

      testWidgets('account', (tester) async {
        await open(tester, AppRoutes.account);
        expectFramesFit(tester, AccountScreen, 1);
      });

      testWidgets('rewards', (tester) async {
        await open(tester, AppRoutes.rewards);
        // The first of the list; the others are built when they are scrolled
        // to, or all of them at once.
        final shown = find
            .byWidgetPredicate((w) => w is AvatarView && w.frame != null)
            .evaluate()
            .length;
        expect(shown, 11);
        expectFramesFit(tester, RewardsScreen, 11);
      });

      testWidgets('friends, requests and blocked ones', (tester) async {
        final people = [for (final m in _members.skip(1)) Person.ofMember(m)];
        friends
          ..friends.addAll(people.take(2))
          ..receiveRequest(people.last);
        await open(tester, AppRoutes.friends);
        expectFramesFit(tester, FriendsScreen, 3);
      });

      testWidgets('search results', (tester) async {
        friends.others.addAll([
          for (final m in _members.skip(1)) Person.ofMember(m),
        ]);
        await open(tester, AppRoutes.friends);
        await tester.enterText(find.byType(TextField), 'user_');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expectFramesFit(tester, FriendSearchResults, 3);
      });

      testWidgets('the room, with votes and voice', (tester) async {
        await openRoom(tester, votes: true);
        void expectRow() {
          expectFramesFit(tester, BoardRoomScreen, 4);
          final top = tester.getRect(find.byType(AppBar)).bottom;
          final bottom = tester.getRect(find.byType(DrawingCanvas)).top;
          for (final avatar in find.byType(AvatarView).evaluate()) {
            final rect = tester
                .getRect(find.byWidget(avatar.widget))
                .inflate(avatarFrameReach(36));
            expect(rect.top, greaterThanOrEqualTo(top));
            expect(rect.bottom, lessThanOrEqualTo(bottom));
          }
        }

        expectRow();
        await joinVoice(tester);
        expect(voice.rooms.last.connected, isTrue);
        expectRow();
        // Two of them are not here now.
        expect(
          tester
              .widgetList<AnimatedOpacity>(
                find.descendant(
                  of: find.byType(MemberAvatar),
                  matching: find.byType(AnimatedOpacity),
                ),
              )
              .where((w) => w.opacity < 1),
          hasLength(2),
        );
      });

      testWidgets('a public room with votes', (tester) async {
        await openRoom(tester, votes: true, visibility: BoardVisibility.public);
        expectFramesFit(tester, BoardRoomScreen, 4);
      });

      testWidgets('members sheet', (tester) async {
        await openRoom(tester);
        await openMenu(tester, l10n.manageMembers);
        expectFramesFit(tester, MembersSheet, 4);
      });

      testWidgets('voice panel', (tester) async {
        await openRoom(tester);
        await joinVoice(tester);
        voice.rooms.last
          ..addRemote('u2', _names[1])
          ..addRemote('u3', _names[2]);
        await tester.pump();
        await tester.tap(find.byTooltip(l10n.voiceOpenPanel));
        await tester.pumpAndSettle();
        expectFramesFit(tester, VoicePanel, 3);
      });

      testWidgets('invites', (tester) async {
        friends.friends.addAll([
          for (final m in _members.skip(1)) Person.ofMember(m),
        ]);
        await openRoom(tester);
        await openMenu(tester, l10n.inviteFriends);
        expectFramesFit(tester, InviteFriendsSheet, 3);
      });

      testWidgets('the profile of a member', (tester) async {
        friends.friends.add(Person.ofMember(_members[1]));
        await open(tester, AppRoutes.friends);
        await tester.tap(find.text(_names[1]));
        await tester.pumpAndSettle();
        expectFramesFit(tester, PersonProfile, 1);
      });

      testWidgets('the vote to delete a board has none', (tester) async {
        await openRoom(tester, deletion: true);
        final small = find.byWidgetPredicate(
          (w) => w is AvatarView && w.size == 24,
        );
        expect(small, findsNWidgets(4));
        expectFramesFit(tester, BoardRoomScreen, 4);
      });

      testWidgets('community cards have none, post pages do', (tester) async {
        await open(tester, AppRoutes.community);
        expect(find.byType(PostCard), findsNWidgets(4));
        expectFramesFit(tester, CommunityScreen, 0);
        for (var artists = 1; artists <= 4; artists++) {
          await tester.tap(find.byType(PostThumbnail).at(artists - 1));
          await tester.pumpAndSettle();
          expectFramesFit(tester, PostScreen, artists);
          Navigator.of(tester.element(find.byType(PostScreen))).pop();
          await tester.pumpAndSettle();
        }
      });
    });
  }

  testWidgets('the speaking ring and the badge are over the frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(
          child: MemberAvatar(
            member: _members.first,
            size: 36,
            online: true,
            speaking: true,
          ),
        ),
      ),
    );
    await tester.pump();
    Finder inside(Type type, Finder matching) =>
        find.descendant(of: find.byType(type), matching: matching);
    // The ring is a foreground painter around the avatar with its frame.
    final ring = tester.widget<CustomPaint>(
      inside(SpeakingRing, find.byType(CustomPaint)).first,
    );
    expect(ring.foregroundPainter, isNotNull);
    expect(ring.foregroundPainter, isNot(isA<AvatarFramePainter>()));
    expect(
      find.descendant(
        of: find.byWidget(ring),
        matching: find.byType(AvatarView),
      ),
      findsOneWidget,
    );
    // The badge comes after the avatar.
    final stack = tester.widget<Stack>(
      inside(SpeakingRing, find.byType(Stack)).first,
    );
    expect(stack.children.first, isA<AvatarView>());
    expect(stack.children.last, isA<PositionedDirectional>());
  });
}
