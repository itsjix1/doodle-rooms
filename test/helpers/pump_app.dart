import 'package:doodle_rooms/app.dart';
import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_router.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/boards/application/boards_providers.dart';
import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/data/strokes_repository.dart';
import 'package:doodle_rooms/features/canvas/application/canvas_providers.dart';
import 'package:doodle_rooms/features/challenge/application/challenge_providers.dart';
import 'package:doodle_rooms/features/community/application/community_providers.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/friends/application/friends_providers.dart';
import 'package:doodle_rooms/features/ideas/application/daily_idea_providers.dart';
import 'package:doodle_rooms/features/live/application/live_providers.dart';
import 'package:doodle_rooms/features/live/data/board_channel.dart';
import 'package:doodle_rooms/features/progress/application/progress_providers.dart';
import 'package:doodle_rooms/features/scrapbook/application/scrapbook_providers.dart';
import 'package:doodle_rooms/features/voice/application/voice_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth_repository.dart';
import 'fake_boards_repository.dart';
import 'fake_challenge.dart';
import 'fake_community.dart';
import 'fake_friends.dart';
import 'fake_ideas.dart';
import 'fake_progress.dart';
import 'fake_realtime.dart';
import 'fake_scrapbook.dart';
import 'fake_strokes_repository.dart';
import 'fake_supabase_realtime.dart';
import 'fake_voice.dart';
import 'memory_locale_store.dart';
import 'memory_room_tips_store.dart';

/// Texts sent to the share sheet by [pumpApp]'s fake.
typedef SharedTexts = List<String>;

/// Pumps the whole app on a phone-sized screen with [repository] and
/// [boards] (an empty [FakeBoardsRepository] by default), [strokes] and
/// [drafts] (empty fakes by default), and [realtime] for the live channels
/// (a fake hub by default; nothing touches the network). Shared texts go to
/// [shared] instead of the system share sheet. Room tips are remembered in
/// [tips]; by default every user has already seen them. Voice uses the
/// fakes of [voice], scrapbooks those of [scrapbook], and the rounds of
/// challenges are played on [challenge]. Posts are those of [community]
/// (or [communityRepository]). Levels and rewards are those of [progress],
/// friends and invites those of [friends], and the idea of the day is that of
/// [ideas] unless it was dismissed in [dismissedIdeas]. The language is kept
/// in [localeStore].
///
/// With [transport], rooms use the app's real live channel
/// ([SupabaseBoardChannel]) and its diagnostics over that Realtime server
/// instead of [realtime].
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required FakeAuthRepository repository,
  BoardsRepository? boards,
  StrokesRepository? strokes,
  DraftStore? drafts,
  FakeRealtimeHub? realtime,
  FakeRealtimeServer? transport,
  SharedTexts? shared,
  MemoryRoomTipsStore? tips,
  FakeVoice? voice,
  FakeScrapbook? scrapbook,
  FakeChallengeServer? challenge,
  FakeCommunity? community,
  CommunityRepository? communityRepository,
  FakeProgressRepository? progress,
  FakeFriendsRepository? friends,
  FakeDailyIdeaRepository? ideas,
  MemoryDismissedIdeaStore? dismissedIdeas,
  Locale? locale,
  MemoryLocaleStore? localeStore,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final fakeVoice = voice ?? FakeVoice();
  final fakeScrapbook = scrapbook ?? FakeScrapbook();
  final fakeCommunity = community ?? FakeCommunity();
  final fakeBoards = boards ?? FakeBoardsRepository();
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      localeStoreProvider.overrideWithValue(localeStore ?? MemoryLocaleStore()),
      boardsRepositoryProvider.overrideWithValue(fakeBoards),
      friendsRepositoryProvider.overrideWithValue(
        (friends ?? FakeFriendsRepository())..boards = fakeBoards,
      ),
      dailyIdeaRepositoryProvider.overrideWithValue(
        (ideas ?? FakeDailyIdeaRepository())..boards = fakeBoards,
      ),
      dismissedIdeaStoreProvider.overrideWithValue(
        dismissedIdeas ?? MemoryDismissedIdeaStore(),
      ),
      strokesRepositoryProvider.overrideWithValue(
        strokes ?? FakeStrokesRepository(),
      ),
      draftStoreProvider.overrideWithValue(drafts ?? MemoryDraftStore()),
      boardChannelFactoryProvider.overrideWith((ref) {
        if (transport == null) return (realtime ?? FakeRealtimeHub()).open;
        final diagnostics = ref.watch(liveDiagnosticsProvider);
        return ({required boardId, required userId}) => SupabaseBoardChannel(
          transport.client(userId),
          boardId: boardId,
          userId: userId,
          diagnostics: diagnostics.of(boardId),
        );
      }),
      shareTextProvider.overrideWithValue((text) async => shared?.add(text)),
      roomTipsStoreProvider.overrideWithValue(
        tips ?? MemoryRoomTipsStore(seenByEveryone: true),
      ),
      voiceTokenRepositoryProvider.overrideWithValue(fakeVoice.tokens),
      voiceRoomFactoryProvider.overrideWithValue(fakeVoice.rooms.create),
      micPermissionProvider.overrideWithValue(fakeVoice.permission),
      boardItemsRepositoryProvider.overrideWithValue(
        fakeScrapbook.server.as('user-1'),
      ),
      mediaRepositoryProvider.overrideWithValue(fakeScrapbook.media),
      mediaCacheProvider.overrideWithValue(fakeScrapbook.cache),
      challengeRepositoryProvider.overrideWithValue(
        (challenge ?? FakeChallengeServer()).as('user-1'),
      ),
      communityRepositoryProvider.overrideWith(
        (ref) =>
            communityRepository ??
            fakeCommunity.server.as(ref.watch(authUserIdProvider)),
      ),
      thumbnailCacheProvider.overrideWithValue(fakeCommunity.cache),
      postThumbnailsProvider.overrideWith(
        (ref) =>
            fakeCommunity.thumbnails(ref.watch(communityRepositoryProvider)),
      ),
      progressRepositoryProvider.overrideWithValue(
        progress ?? FakeProgressRepository(),
      ),
      openLinkProvider.overrideWithValue(fakeCommunity.open),
      photoSourceProvider.overrideWithValue(fakeScrapbook.photos),
      cameraPermissionProvider.overrideWithValue(fakeScrapbook.camera),
      imageProcessorProvider.overrideWithValue(fakeScrapbook.process),
      shareImageProvider.overrideWithValue(
        (png, {subject}) async => fakeScrapbook.shared.add(png),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (locale != null) {
    container.read(localeProvider.notifier).setLocale(locale);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const DoodleRoomsApp(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Navigates with the app router and waits for the result.
Future<void> goTo(
  WidgetTester tester,
  ProviderContainer container,
  String location,
) async {
  container.read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

/// The current router location.
String currentLocation(ProviderContainer container) =>
    container.read(routerProvider).state.uri.toString();
