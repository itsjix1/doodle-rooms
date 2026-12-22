import 'dart:convert';
import 'dart:io';

import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/progress/data/progress_repository.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';

/// Real answers of `my_progress()`, `get_profile_showcase()` and
/// `get_board_members()`: level 3, with a title, one achievement on the
/// profile, and nothing new.
Map<String, dynamic> serverProgressAnswers() => jsonDecode(
  File('test/features/progress/server_progress.json').readAsStringSync(),
) as Map<String, dynamic>;

/// The progress of one user on the server. Several apps can share it.
class FakeProgressRepository implements ProgressRepository {
  FakeProgressRepository() : _answers = serverProgressAnswers(), profiles = {} {
    json['title'] = null;
    json['showcase'] = <dynamic>[];
  }

  final Map<String, dynamic> _answers;

  /// What `my_progress()` answers; tests change it.
  Map<String, dynamic> get json => _answers['progress'] as Map<String, dynamic>;

  /// What members of a shared board see, by user id.
  final Map<String, ProfileShowcase> profiles;

  /// Every call fails with it until it is cleared.
  BoardFailure? failure;

  final List<String> calls = [];

  Map<String, dynamic> _entry(String list, String id) =>
      (json[list] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
        (item) => item['id'] == id,
      );

  void unlockReward(String id) => _entry('rewards', id)['unlocked'] = true;

  /// The user reached it, and nobody told them yet.
  void unlockAchievement(String id) => _entry('achievements', id)
    ..['unlocked_at'] = '2026-12-22T12:00:00+00:00'
    ..['new'] = true;

  void reachLevel(int level) => json
    ..['level'] = level
    ..['new_level'] = level;

  void _call(String call) {
    calls.add(call);
    if (failure case final failure?) throw BoardFailureException(failure);
  }

  /// The calls that change something.
  List<String> get changes => [
    for (final call in calls)
      if (call != 'fetch') call,
  ];

  @override
  Future<Progress> fetchProgress() async {
    _call('fetch');
    return Progress.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> markSeen({
    int? level,
    List<String> achievementIds = const [],
  }) async {
    _call('seen $level $achievementIds');
    if (level != null) json['new_level'] = null;
    for (final id in achievementIds) {
      _entry('achievements', id)['new'] = false;
    }
  }

  @override
  Future<void> equip(RewardKind kind, String? rewardId) async {
    _call('equip ${kind.name} $rewardId');
    json[kind.name] = rewardId;
  }

  @override
  Future<void> setShowcase(List<String> achievementIds) async {
    _call('showcase $achievementIds');
    if (achievementIds.length > kMaxShowcase) {
      throw const BoardFailureException(BoardFailure.showcaseLimit);
    }
    json['showcase'] = achievementIds;
  }

  @override
  Future<ProfileShowcase> fetchShowcase(String userId) async {
    _call('profile $userId');
    return profiles[userId] ??
        ProfileShowcase.fromJson(_answers['showcase'] as Map<String, dynamic>);
  }
}
