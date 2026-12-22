import 'package:supabase_flutter/supabase_flutter.dart';

import '../../boards/data/board_error_mapper.dart';
import '../../boards/domain/board_failure.dart';
import '../domain/progress.dart';

/// Levels, achievements and rewards. Everything is granted by the server.
///
/// Methods throw [BoardFailureException].
abstract interface class ProgressRepository {
  /// Everything about the signed-in user.
  Future<Progress> fetchProgress();

  /// Remembers that the user was told about [level] and [achievementIds].
  Future<void> markSeen({int? level, List<String> achievementIds = const []});

  /// Wears a frame or a title; null takes it off.
  Future<void> equip(RewardKind kind, String? rewardId);

  /// Picks the achievements on the user's profile, at most [kMaxShowcase].
  Future<void> setShowcase(List<String> achievementIds);

  /// The profile of the user, of a friend, or of someone they share a board
  /// with.
  Future<ProfileShowcase> fetchShowcase(String userId);
}

class SupabaseProgressRepository implements ProgressRepository {
  SupabaseProgressRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String function, [Map<String, dynamic>? params]) async {
    try {
      return await _client.rpc<T>(function, params: params);
    } catch (error) {
      throw BoardFailureException(mapBoardError(error), error);
    }
  }

  @override
  Future<Progress> fetchProgress() async => Progress.fromJson(
    Map<String, dynamic>.from(await _rpc<dynamic>('my_progress') as Map),
  );

  @override
  Future<void> markSeen({int? level, List<String> achievementIds = const []}) =>
      _rpc<dynamic>('mark_progress_seen', {
        'p_level': level,
        'p_achievements': achievementIds,
      });

  @override
  Future<void> equip(RewardKind kind, String? rewardId) => _rpc<dynamic>(
    'equip_reward',
    {'p_kind': kind.name, 'p_reward_id': rewardId},
  );

  @override
  Future<void> setShowcase(List<String> achievementIds) =>
      _rpc<dynamic>('set_showcase', {'p_achievements': achievementIds});

  @override
  Future<ProfileShowcase> fetchShowcase(String userId) async =>
      ProfileShowcase.fromJson(
        Map<String, dynamic>.from(
          await _rpc<dynamic>('get_profile_showcase', {'p_user_id': userId})
              as Map,
        ),
      );
}
