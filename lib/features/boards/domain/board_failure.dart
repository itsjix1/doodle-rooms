/// Reasons a board action can fail, independent of the backend.
///
/// The presentation layer turns these into localized messages; raw backend
/// errors are never shown to the user.
enum BoardFailure {
  /// No signed-in user, or the session ended.
  notSignedIn,

  /// The account is not completed yet (no profile).
  profileRequired,

  invalidTitle,
  invalidSettings,
  typeNotAvailable,
  tooManyBoards,

  /// No board with this code, or the user cannot see it.
  boardNotFound,
  boardFull,
  boardClosed,
  noBoardAvailable,

  /// The user is not (or no longer) a member of the board.
  notAMember,
  notAdmin,

  /// The member being promoted or removed already left.
  memberNotFound,
  cannotRemoveSelf,

  /// The board has as many strokes as it can hold.
  strokeLimit,

  /// The server refused the drawing as malformed (an app bug, not
  /// something the user can fix).
  invalidDrawing,

  network,
  unknown,
}

class BoardFailureException implements Exception {
  const BoardFailureException(this.failure, [this.cause]);

  final BoardFailure failure;

  /// Original error, for logging only.
  final Object? cause;

  @override
  String toString() => 'BoardFailureException($failure, cause: $cause)';
}
