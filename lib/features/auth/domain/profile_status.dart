/// Whether the signed-in user has a profile yet.
enum ProfileStatus {
  /// Nobody is signed in.
  signedOut,

  /// The profile is being fetched.
  loading,

  /// The user has a profile.
  complete,

  /// Signed in without a profile (first Google sign-in): the user has to
  /// complete their account before using the app.
  missing,

  /// The profile could not be fetched; it is retried automatically.
  unknown,
}
