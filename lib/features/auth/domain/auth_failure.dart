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
