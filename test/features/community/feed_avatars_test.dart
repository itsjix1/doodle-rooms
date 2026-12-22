import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/community/data/community_repository.dart';
import 'package:doodle_rooms/features/community/domain/post.dart';
import 'package:doodle_rooms/features/community/presentation/widgets/credit_avatars.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

/// A feed that was read before.
class _ReadFeed implements CommunityRepository {
  _ReadFeed(this.posts);

  final List<Post> posts;

  @override
  Future<List<Post>> fetchPosts(
    PostList list, {
    Post? after,
    int limit = kPostsPageSize,
  }) async => posts;

  @override
  Future<List<Stroke>> postStrokes(String postId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The feed as the server sends it, with every avatar once, on screen.
void main() {
  late List<Post> posts;

  // The client reads answers in an isolate, which a widget test cannot wait
  // for.
  setUp(() async {
    final answers = jsonDecode(
      File('test/features/community/server_answers.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response.bytes(
          utf8.encode(jsonEncode(answers['feedWithAvatars'])),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    posts = await SupabaseCommunityRepository(client)
        .fetchPosts(PostList.newest);
  });

  testWidgets('the feed shows the avatars its credits refer to', (
    tester,
  ) async {
    final container = await pumpApp(
      tester,
      repository: FakeAuthRepository(),
      communityRepository: _ReadFeed(posts),
    );
    await goTo(tester, container, AppRoutes.community);

    final shown = [
      for (final view in tester.widgetList<AvatarView>(
        find.descendant(
          of: find.byType(CreditAvatars),
          matching: find.byType(AvatarView),
        ),
      ))
        (view.name, view.avatar),
    ];
    // Two posts by ana, one of them with omar, and with someone who does not
    // show their name.
    expect(shown.map((s) => s.$1), ['ana', 'ana', 'omar']);
    expect(shown[0].$2.kind, AvatarKind.drawn);
    expect(shown[1].$2, same(shown[0].$2));
    expect(shown[2].$2.preset, AvatarPreset.owl);
    expect(find.textContaining('فنان آخر'), findsOneWidget);
  });
}
