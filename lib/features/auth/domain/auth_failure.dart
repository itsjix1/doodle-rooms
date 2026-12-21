/// Reasons an auth action can fail, independent of the backend.
///
/// The presentation layer turns these into localized messages; raw backend
/// errors are never shown to the user.
enum AuthFailure {
  invalidCredentials,
  emailNotConfirmed,
  emailAlreadyRegistered,
  usernameTaken,
  weakPassword,
  samePassword,
  invalidOrExpiredCode,
  invalidEmail,
  tooManyRequests,
  signUpRejected,
  signUpDisabled,

  /// Google sign-in failed (not cancelled: cancelling is not an error).
  googleSignInFailed,

  // Account completion (complete_profile).
  invalidUsername,
  invalidDisplayName,
  invalidBirthDate,
  tooYoung,
  profileAlreadyExists,

  // Account editing.
  /// The username was changed less than `kUsernameCooldown` ago.
  usernameCooldown,

  /// The current password, asked for before changing it, is wrong.
  wrongCurrentPassword,

  /// The drawing is over the limits of an avatar.
  avatarTooLarge,

  /// No signed-in user, or the account no longer exists.
  notSignedIn,

  network,
  unknown,
}

class AuthFailureException implements Exception {
  const AuthFailureException(this.failure, [this.cause]);

  final AuthFailure failure;

  /// Original error, for logging only.
  final Object? cause;

  @override
  String toString() => 'AuthFailureException($failure, cause: $cause)';
}
