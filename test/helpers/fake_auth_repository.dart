import 'dart:async';

import 'package:doodle_rooms/core/theme/app_colors.dart';
import 'package:doodle_rooms/features/auth/data/auth_repository.dart';
import 'package:doodle_rooms/features/auth/domain/account.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/auth/domain/auth_validators.dart';
import 'package:doodle_rooms/features/auth/domain/profile.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';

/// What the fake Google account picker does when tapped.
enum FakeGoogleOutcome { cancel, newUser, existingUser, fail }

/// In-memory [AuthRepository] for widget tests.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({String? signedInUserId, Profile? profile})
    : _userId = signedInUserId {
    if (profile != null) profiles[profile.id] = profile;
  }

  /// A signed-in repository with a sample profile.
  /// They said no to being found, so nothing asks them about it.
  factory FakeAuthRepository.signedIn({
    String displayName = 'سارة',
    bool? discoverable = false,
  }) => FakeAuthRepository(
    signedInUserId: 'user-1',
    profile: Profile(
      id: 'user-1',
      username: 'sara',
      displayName: displayName,
      avatarColor: AppColors.lavender,
      discoverable: discoverable,
    ),
  );

  /// Signed in with Google for the first time: no profile yet.
  factory FakeAuthRepository.incompleteGoogleUser() =>
      FakeAuthRepository(signedInUserId: googleUserId);

  static const String googleUserId = 'google-1';
  static const String googleName = 'Layla Ahmed';

  final _changes = StreamController<String?>.broadcast();
  String? _userId;

  /// Profiles by user id.
  final Map<String, Profile> profiles = {};

  final Set<String> takenUsernames = {'taken_name'};
  int signOutCalls = 0;
  int fetchProfileCalls = 0;

  FakeGoogleOutcome googleOutcome = FakeGoogleOutcome.newUser;
  int googleSignInCalls = 0;

  /// When set, the next [completeProfile] call throws it.
  AuthFailure? completeProfileFailure;
  final List<({String username, String displayName, DateTime birthDate})>
  completeProfileCalls = [];

  /// When set, [deleteIncompleteAccount] throws it.
  AuthFailure? deleteFailure;
  int deleteIncompleteAccountCalls = 0;
  final Set<String> deletedUserIds = {};

  /// The next [deleteMyAccount] calls throw these, one per call.
  final List<AuthFailure> deleteMyAccountFailures = [];
  int deleteMyAccountCalls = 0;

  /// When set, [deleteMyAccount] waits for it.
  Completer<void>? deleteMyAccountGate;

  /// When set, [signOut] still signs out but then throws it.
  AuthFailure? signOutFailure;

  /// What [fetchAccount] answers. By default, an account with a password.
  Account account = Account(
    email: 'sara@example.com',
    hasPassword: true,
    birthDate: DateTime(1998, 5, 20),
  );

  /// When set, [fetchAccount] throws it.
  AuthFailure? fetchAccountFailure;

  /// The next change of the account throws it.
  AuthFailure? accountFailure;

  /// The changes of the account that worked, like `username sara_2`.
  final List<String> accountCalls = [];

  /// Addresses whose code is still needed before the email changes.
  final Set<String> _unconfirmed = {};

  static const String emailCode = '123456';
  static const String password = 'old-password';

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
  Future<bool> signInWithGoogle() async {
    googleSignInCalls++;
    switch (googleOutcome) {
      case FakeGoogleOutcome.cancel:
        return false;
      case FakeGoogleOutcome.fail:
        throw const AuthFailureException(AuthFailure.googleSignInFailed);
      case FakeGoogleOutcome.newUser:
        _setUser(googleUserId);
      case FakeGoogleOutcome.existingUser:
        _setUser('user-1');
    }
    return true;
  }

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
    final failure = signOutFailure;
    if (failure != null) throw AuthFailureException(failure);
  }

  @override
  Future<bool> isUsernameAvailable(String username) async =>
      !takenUsernames.contains(username);

  @override
  Future<Profile?> fetchProfile(String userId) async {
    fetchProfileCalls++;
    return userId == _userId ? profiles[userId] : null;
  }

  @override
  String? get suggestedDisplayName =>
      _userId == googleUserId ? googleName : null;

  @override
  Future<void> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
  }) async {
    completeProfileCalls.add((
      username: username,
      displayName: displayName,
      birthDate: birthDate,
    ));
    final failure = completeProfileFailure;
    if (failure != null) {
      completeProfileFailure = null;
      throw AuthFailureException(failure);
    }
    final userId = _userId!;
    profiles[userId] = Profile(
      id: userId,
      username: normalizeUsername(username),
      displayName: normalizeDisplayName(displayName),
      avatarColor: AppColors.lavender,
    );
  }

  @override
  Future<void> deleteIncompleteAccount() async {
    deleteIncompleteAccountCalls++;
    final failure = deleteFailure;
    if (failure != null) throw AuthFailureException(failure);
    deletedUserIds.add(_userId!);
  }

  @override
  Future<void> deleteMyAccount() async {
    deleteMyAccountCalls++;
    await deleteMyAccountGate?.future;
    if (deleteMyAccountFailures.isNotEmpty) {
      throw AuthFailureException(deleteMyAccountFailures.removeAt(0));
    }
    deletedUserIds.add(_userId!);
    profiles.remove(_userId);
  }

  void _accountCall(String call) {
    final failure = accountFailure;
    if (failure != null) {
      accountFailure = null;
      throw AuthFailureException(failure);
    }
    accountCalls.add(call);
  }

  void _changeProfile({
    String? username,
    String? displayName,
    Avatar? avatar,
    String? language,
    bool? discoverable,
  }) {
    final old = profiles[_userId]!;
    profiles[old.id] = Profile(
      id: old.id,
      username: username ?? old.username,
      displayName: displayName ?? old.displayName,
      avatarColor: old.avatarColor,
      avatar: avatar ?? old.avatar,
      language: language ?? old.language,
      discoverable: discoverable ?? old.discoverable,
    );
  }

  void _changeAccount({
    String? email,
    String? pendingEmail,
    DateTime? usernameChangedAt,
  }) => account = Account(
    email: email ?? account.email,
    pendingEmail: pendingEmail,
    hasPassword: account.hasPassword,
    birthDate: account.birthDate,
    usernameChangedAt: usernameChangedAt ?? account.usernameChangedAt,
  );

  @override
  Future<Account> fetchAccount() async {
    final failure = fetchAccountFailure;
    if (failure != null) throw AuthFailureException(failure);
    return account;
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    _accountCall('name $displayName');
    _changeProfile(displayName: normalizeDisplayName(displayName));
  }

  @override
  Future<void> changeUsername(String username) async {
    if (takenUsernames.contains(username)) {
      throw const AuthFailureException(AuthFailure.usernameTaken);
    }
    _accountCall('username $username');
    _changeProfile(username: username);
    _changeAccount(
      pendingEmail: account.pendingEmail,
      usernameChangedAt: DateTime.now(),
    );
  }

  @override
  Future<void> setAvatar(Avatar avatar) async {
    _accountCall('avatar ${avatar.preset?.id ?? avatar.kind.name}');
    _changeProfile(avatar: avatar);
  }

  @override
  Future<void> setLanguage(String languageCode) async {
    _accountCall('language $languageCode');
    _changeProfile(language: languageCode);
  }

  @override
  Future<void> setDiscoverable(bool discoverable) async {
    _accountCall('discoverable $discoverable');
    _changeProfile(discoverable: discoverable);
  }

  @override
  Future<void> requestEmailChange(String newEmail) async {
    _accountCall('email $newEmail');
    _changeAccount(pendingEmail: newEmail);
    _unconfirmed.addAll([account.email, newEmail]);
  }

  @override
  Future<void> resendEmailChangeCodes(String currentEmail) async {
    _accountCall('resend $currentEmail');
    _unconfirmed.addAll([account.email, account.pendingEmail!]);
  }

  @override
  Future<bool> confirmEmailChange({
    required String address,
    required String code,
  }) async {
    if (code != emailCode) {
      throw const AuthFailureException(AuthFailure.invalidOrExpiredCode);
    }
    _accountCall('confirm $address');
    _unconfirmed.remove(address);
    if (_unconfirmed.isNotEmpty) return false;
    _changeAccount(email: account.pendingEmail);
    return true;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword != password) {
      throw const AuthFailureException(AuthFailure.wrongCurrentPassword);
    }
    _accountCall('password $newPassword');
  }
}
