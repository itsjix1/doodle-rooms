import 'dart:async';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/data/auth_repository.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';

/// In-memory [AuthRepository] for widget tests.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({String? signedInUserId, this.profile})
    : _userId = signedInUserId;

  /// A signed-in repository with a sample profile.
  factory FakeAuthRepository.signedIn({String displayName = 'سارة'}) =>
      FakeAuthRepository(
        signedInUserId: 'user-1',
        profile: Profile(
          id: 'user-1',
          username: 'sara',
          displayName: displayName,
          avatarColor: AppColors.lavender,
        ),
      );

  final _changes = StreamController<String?>.broadcast();
  String? _userId;
  final Profile? profile;

  final Set<String> takenUsernames = {'taken_name'};
  int signOutCalls = 0;
  int fetchProfileCalls = 0;

  void _setUser(String? id) {
    _userId = id;
    _changes.add(id);
  }

  @override
  String? get currentUserId => _userId;

  @override
  Stream<String?> userIdChanges() => _changes.stream;

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
    required DateTime birthDate,
  }) async => true;

  @override
  Future<void> verifySignUpCode({
    required String email,
    required String code,
  }) async => _setUser('user-1');

  @override
  Future<void> resendSignUpCode(String email) async {}

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async => _setUser('user-1');

  @override
  Future<void> sendPasswordResetCode(String email) async {}

  @override
  Future<void> verifyPasswordResetCode({
    required String email,
    required String code,
  }) async => _setUser('user-1');

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _setUser(null);
  }

  @override
  Future<bool> isUsernameAvailable(String username) async =>
      !takenUsernames.contains(username);

  @override
  Future<Profile?> fetchProfile(String userId) async {
    fetchProfileCalls++;
    return userId == _userId ? profile : null;
  }
}
