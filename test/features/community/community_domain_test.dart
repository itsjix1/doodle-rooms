import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:doodle_rooms/features/boards/data/board_error_mapper.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/community/data/avatar_book.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/data/post_thumbnails.dart';
import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/community_messages.dart';
import 'package:doodle_rooms/l10n/app_localizations_ar.dart';
import 'package:doodle_rooms/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_challenge.dart';
import '../../helpers/fake_community.dart';
import '../../helpers/fake_scrapbook.dart';

void main() {
  // Answers of the functions in supabase/migrations/*_community_*.sql, as a
  // database gave them.
  final answers = jsonDecode(
    File('test/features/community/server_answers.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  /// A list of posts as the server sends it to this version of the app.
  Map<String, dynamic> listed(
    Object? rows, {
    String as = 'posts',
    Map<String, dynamic> avatars = const {},
  }) => {as: rows, 'avatars': avatars};

  group('SupabaseCommunityRepository', () {
    late List<({String function, Map<String, dynamic> params})> requests;
    late Object? answer;
    late int status;
    late SupabaseCommunityRepository repository;

    setUp(() {
      requests = [];
      answer = null;
      status = 200;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add((
            function: request.url.pathSegments.last,
            params:
                jsonDecode(request.body) as Map<String, dynamic>? ?? const {},
          ));
          return http.Response.bytes(
            utf8.encode(jsonEncode(answer)),
            status,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      repository = SupabaseCommunityRepository(client);
    });

    test('reads a feed', () async {
      answer = listed(answers['feed']);
      final [versus, team, board] = await repository.fetchPosts(
        PostList.newest,
      );
      expect(requests.single.function, 'get_community_feed');
      expect(requests.single.params, {
        'p_feed': 'newest',
        'p_limit': 10,
        'p_avatars': true,
      });

      expect(versus.kind, PostKind.versus);
      expect(versus.credits.single.name, isNull);
      expect(versus.idea!.mood, PromptMood.twist);
      expect(versus.idea!.text('en'), startsWith('The biggest thing'));
      expect(team.kind, PostKind.team);
      expect(team.credits, hasLength(2));
      expect(board.kind, PostKind.board);
      expect(board.idea, isNull);
      expect(board.credits.map((c) => c.name), ['ana', null]);
      expect(board.status, PostStatus.published);
      expect(board.count(PostReaction.love), 1);
      expect(board.myReactions, {PostReaction.love, PostReaction.cute});
      expect(board.isMine, isFalse);
      expect(board.createdAt.isUtc, isTrue);
    });

    group('avatars', () {
      Map<String, dynamic> answerOf(String name) =>
          jsonDecode(jsonEncode(answers[name])) as Map<String, dynamic>;

      test('are found by the key of a credit', () async {
        answer = answers['feedWithAvatars'];
        final [alone, shared] = await repository.fetchPosts(PostList.newest);

        final ana = alone.credits.single;
        expect(ana.name, 'ana');
        expect(ana.avatar.kind, AvatarKind.drawn);
        expect(ana.avatar.strokes.single.points, [100, 100, 540.5, 900]);

        final [sameAna, omar, hidden] = shared.credits;
        // Read once, whatever the number of credits.
        expect(sameAna.avatar, same(ana.avatar));
        expect(omar.avatar.preset, AvatarPreset.owl);
        expect(hidden.name, isNull);
        expect(hidden.avatar, Avatar.none);
      });

      test('come with the notices too', () async {
        answer = answers['noticesWithAvatars'];
        final notice = (await repository.notices()).single;
        expect(requests.single.params, {'p_avatars': true});
        expect(notice.post.credits.first.avatar.kind, AvatarKind.drawn);
      });

      test('are kept by key from one answer to the next', () async {
        answer = answers['feedWithAvatars'];
        final before = await repository.fetchPosts(PostList.newest);
        // Not even read again: this one is broken.
        final next = answerOf('feedWithAvatars');
        final avatars = next['avatars'] as Map<String, dynamic>;
        for (final key in avatars.keys.toList()) {
          avatars[key] = {'avatar_kind': 'none'};
        }
        answer = next;
        final after = await repository.fetchPosts(PostList.newest);
        expect(
          after.first.credits.single.avatar,
          same(before.first.credits.single.avatar),
        );
      });

      test('that are missing or unknown leave the initial', () async {
        answer = answerOf('feedWithAvatars')..['avatars'] = const {};
        final posts = await repository.fetchPosts(PostList.newest);
        expect(posts.first.credits.single.name, 'ana');
        expect(posts.first.credits.single.avatar, Avatar.none);
      });

      test('a hidden name has none, whatever the server says', () {
        final credit = PostCredit.fromJson(const {
          'name': null,
          'me': false,
          'avatar': 'k',
        }, (_) => const CreditAvatar(avatar: Avatar.preset(AvatarPreset.cat)));
        expect(credit.avatar, Avatar.none);
        expect(credit.avatarColor, AppColors.lavender);
      });

      test('those not needed for longest are forgotten first', () {
        Map<String, dynamic> preset(String id) => {
          'avatar_kind': 'preset',
          'avatar_preset': id,
          'avatar_color': '#F07C9B',
        };
        final book = AvatarBook(capacity: 2);
        book.read({'a': preset('animal_cat')});
        book.read({'b': preset('animal_owl')});
        book.read({'a': preset('animal_cat')});
        // A page larger than the book still finds all of its own.
        final page = book.read({
          'c': preset('animal_fox'),
          'd': preset('animal_owl'),
          'e': preset('animal_cat'),
        });
        for (final key in ['c', 'd', 'e']) {
          expect(page(key)?.color, AppColors.pink, reason: key);
        }
        final later = book.read(const {});
        expect(later('a'), isNull);
        expect(later('b'), isNull);
        expect(later('e'), isNotNull);
      });
    });

    test('asks for the next page after the last post', () async {
      final last = Post.fromJson(
        ((answers['top'] as List).single as Map).cast<String, dynamic>(),
        (_) => null,
      );
      answer = listed(const <dynamic>[]);
      await repository.fetchPosts(PostList.newest, after: last);
      await repository.fetchPosts(PostList.top, after: last);
      await repository.fetchPosts(PostList.mine, after: last);
      final cursor = {
        'p_limit': 10,
        'p_avatars': true,
        'p_before_created_at': '2026-12-20T00:53:27.790Z',
        'p_before_id': last.id,
      };
      expect(requests.map((r) => r.function), [
        'get_community_feed',
        'get_community_feed',
        'my_posts',
      ]);
      expect(requests[0].params, {...cursor, 'p_feed': 'newest'});
      expect(requests[1].params, {
        ...cursor,
        'p_feed': 'top',
        'p_before_reactions': 2,
      });
      expect(requests[2].params, cursor);
    });

    test('reads own posts, notices and the posts of a board', () async {
      answer = listed(answers['mine']);
      final mine = await repository.fetchPosts(PostList.mine);
      expect(mine.map((p) => p.nameShown), [false, true]);
      expect(mine.last.credits.first.isMe, isTrue);

      answer = listed(answers['notices'], as: 'notices');
      final notices = await repository.notices();
      expect(notices.map((n) => n.id), [2, 1]);
      expect(notices.every((n) => !n.seen && n.post.isMine), isTrue);

      answer = answers['freePosts'];
      final free = (await repository.boardPosts('b1')).single;
      expect(free.work, const WorkRef.board('b1'));
      expect(free.nameShown, isTrue);

      answer = answers['versusPosts'];
      final versus = (await repository.boardPosts('b2')).single;
      expect(
        versus.work,
        WorkRef.round(
          'b2',
          answers['versusRound'] as String,
          drawingId: answers['versusDrawing'] as String,
        ),
      );
      expect(versus.status, PostStatus.withdrawn);
      expect(requests.last.params, {'p_board_id': 'b2'});
    });

    test('reads the strokes of a post', () async {
      answer = answers['strokes'];
      final strokes = await repository.postStrokes('p1');
      expect(strokes.map((s) => s.seq), [1, 2]);
      expect(requests.single.params, {
        'p_post_id': 'p1',
        'p_after_seq': 0,
        'p_limit': 1000,
      });
    });

    test('sends what a user does', () async {
      await repository.publish(
        const WorkRef.round('b1', 'r1', drawingId: 'd1'),
        showName: true,
      );
      answer = 'Moon cat';
      expect(await repository.addTitle('p1', 'Moon cat'), 'Moon cat');
      answer = null;
      await repository.withdraw('p1');
      await repository.setNameShown('p1', shown: false);
      await repository.setHidden('p1', hidden: true);
      await repository.report('p1', ReportReason.personalInfo);
      await repository.markNoticesSeen(7);
      answer = answers['counts'];
      final counts = await repository.setReaction(
        'p1',
        PostReaction.love,
        on: true,
      );
      expect(counts[PostReaction.love], 1);
      expect(counts[PostReaction.cute], 0);
      expect(
        {for (final r in requests) r.function: r.params},
        {
          'publish_work': {
            'p_board_id': 'b1',
            'p_round_id': 'r1',
            'p_drawing_id': 'd1',
            'p_show_name': true,
          },
          'add_post_title': {'p_post_id': 'p1', 'p_title': 'Moon cat'},
          'withdraw_post': {'p_post_id': 'p1'},
          'set_post_name_shown': {'p_post_id': 'p1', 'p_shown': false},
          'set_post_hidden': {'p_post_id': 'p1', 'p_hidden': true},
          'report_post': {'p_post_id': 'p1', 'p_reason': 'personal_info'},
          'mark_post_notices_seen': {'p_last_id': 7},
          'set_post_reaction': {
            'p_post_id': 'p1',
            'p_reaction': 'love',
            'p_on': true,
          },
        },
      );
    });

    test('a limit says how long to wait', () async {
      status = 400;
      answer = {
        'code': 'P0001',
        'message': 'publish_limit',
        'details': '5400',
        'hint': null,
      };
      await expectLater(
        repository.publish(const WorkRef.board('b1'), showName: false),
        throwsA(
          isA<BoardFailureException>()
              .having((e) => e.failure, 'failure', BoardFailure.publishLimit)
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(minutes: 90),
              ),
        ),
      );
    });
  });

  group('titles', () {
    test('are read, and there may be none', () {
      final json = ((answers['feed'] as List).first as Map)
          .cast<String, dynamic>();
      final old = Post.fromJson(json, (_) => null);
      expect((old.title, old.canAddTitle), (null, false));
      final post = Post.fromJson({
        ...json,
        'title': 'قط على القمر',
        'can_add_title': false,
      }, (_) => null);
      expect(post.title, 'قط على القمر');
      final own = Post.fromJson({
        ...json,
        'title': null,
        'can_add_title': true,
      }, (_) => null);
      expect((own.title, own.canAddTitle), (null, true));
    });

    test('are cleaned like those of boards', () {
      expect(normalizePostTitle('  Moon \n  cat '), 'Moon cat');
      expect(normalizePostTitle('   '), isNull);
      expect(normalizePostTitle(''), isNull);
    });

    test('every reason to refuse one is explained', () {
      for (final code in [
        'not_publisher',
        'post_not_published',
        'title_already_set',
        'title_cleared',
      ]) {
        expect(
          mapBoardError(PostgrestException(message: code, code: 'P0001')),
          BoardFailure.titleNotAvailable,
          reason: code,
        );
      }
    });
  });

  group('Post', () {
    final post = Post.fromJson(
      ((answers['mine'] as List).last as Map).cast<String, dynamic>(),
      (_) => null,
    );

    test('a reaction counts once', () {
      final once = post.withReaction(PostReaction.funny, on: true);
      expect(once.count(PostReaction.funny), 1);
      expect(once.withReaction(PostReaction.funny, on: true), same(once));
      final none = once.withReaction(PostReaction.funny, on: false);
      expect(none.count(PostReaction.funny), 0);
      expect(none.myReactions, isEmpty);
    });

    test('only the own name changes', () {
      final hidden = post.withMyName(null);
      expect(hidden.nameShown, isFalse);
      expect(hidden.credits.map((c) => c.name), [null, null]);
      final shown = hidden.withMyName(
        const Profile(
          id: 'me',
          username: 'ana',
          displayName: 'Ana',
          avatarColor: AppColors.pink,
          avatar: Avatar.preset(AvatarPreset.cat),
        ),
      );
      expect(shown.credits.map((c) => c.name), ['Ana', null]);
      // The avatar comes and goes with the name.
      expect(shown.credits.first.avatar.preset, AvatarPreset.cat);
      expect(shown.credits.first.avatarColor, AppColors.pink);
      expect(shown.credits.last.avatar, Avatar.none);
      expect(shown.withMyName(null).credits.first.avatar, Avatar.none);
    });

    test('names the artists in both languages', () {
      final ar = AppLocalizationsAr();
      final en = AppLocalizationsEn();
      expect(ar.artistsOf(post), 'ana، فنان آخر');
      expect(en.artistsOf(post), 'ana, Another artist');
      expect(ar.artistsOf(post.withMyName(null)), 'فنانان آخران');
      expect(en.artistsOf(post.withMyName(null)), '2 other artists');
    });
  });

  group('PostThumbnails', () {
    late MemoryMediaCache cache;
    late List<String> loads;
    late Map<String, Completer<List<Stroke>>> gates;
    late PostThumbnails thumbnails;

    setUp(() {
      cache = MemoryMediaCache();
      loads = [];
      gates = {};
      thumbnails = PostThumbnails(
        cache: cache,
        loadStrokes: (id) {
          loads.add(id);
          return (gates[id] = Completer()).future;
        },
        render: (_) async => tinyPng,
      );
    });

    test('paints a post once and keeps the picture', () async {
      final first = thumbnails.load('p1');
      final second = thumbnails.load('p1');
      await pumpEventQueue();
      gates['p1']!.complete([testStroke('s')]);
      expect(await first, tinyPng);
      expect(await second, tinyPng);
      expect(await thumbnails.load('p1'), tinyPng);
      expect(loads, ['p1']);

      await thumbnails.remove('p1');
      expect(cache.files, isEmpty);
    });

    test('two at a time, skipping what was scrolled away', () async {
      var wanted = true;
      final results = [
        thumbnails.load('p1'),
        thumbnails.load('p2'),
        thumbnails.load('p3', isWanted: () => wanted),
        thumbnails.load('p4'),
      ];
      final skipped = expectLater(results[2], throwsA(isA<ThumbnailSkipped>()));
      // Scrolled back: asks again while the first request still waits.
      final again = thumbnails.load('p3');
      await pumpEventQueue();
      expect(loads, ['p1', 'p2']);

      wanted = false;
      gates['p1']!.complete([]);
      await skipped;
      await pumpEventQueue();
      expect(loads, ['p1', 'p2', 'p4']);
      gates['p4']!.complete([]);
      await pumpEventQueue();
      gates['p3']!.complete([]);
      expect(await again, tinyPng);
      gates['p2']!.complete([]);
      await Future.wait([results[0], results[1], results[3]]);
    });

    test('a failure makes way for the next', () async {
      final failing = [thumbnails.load('p1'), thumbnails.load('p2')];
      final next = thumbnails.load('p3');
      final checks = [
        for (final load in failing)
          expectLater(load, throwsA(isA<BoardFailureException>())),
      ];
      await pumpEventQueue();
      for (final id in ['p1', 'p2']) {
        gates[id]!.completeError(
          const BoardFailureException(BoardFailure.network),
        );
      }
      await Future.wait(checks);
      await pumpEventQueue();
      gates['p3']!.complete([]);
      expect(await next, tinyPng);
      expect(cache.files.keys, ['posts/p3.png']);
    });

    testWidgets('are painted from the strokes', (tester) async {
      await tester.runAsync(() async {
        final png = await renderThumbnail([testStroke('s')]);
        expect(png.take(4), Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]));
        // Width and height of the IHDR chunk.
        final size = ByteData.sublistView(png, 16, 24);
        expect([size.getUint32(0), size.getUint32(4)], [540, 720]);
      });
    });
  });
}
