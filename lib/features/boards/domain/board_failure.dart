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

  /// Too many failed joins by code; see [BoardFailureException.retryAfter].
  tooManyAttempts,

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

  /// A scrapbook holds no more items, or no more images.
  itemLimit,
  imageLimit,

  /// The server refused a scrapbook item as malformed.
  invalidItem,

  /// The scrapbook item was deleted in the meantime.
  itemGone,

  /// Only the author (or, to delete it, an admin) may change the item.
  notItemAuthor,

  /// Storage refused the image file: the board is full or closed, or the
  /// user is not a member any more.
  uploadRefused,

  network,
  unknown,
}

class BoardFailureException implements Exception {
  const BoardFailureException(this.failure, [this.cause, this.retryAfter]);

  final BoardFailure failure;

  /// How long to wait before trying again, when the server said so.
  final Duration? retryAfter;

  /// Original error, for logging only.
  final Object? cause;

  @override
  String toString() => 'BoardFailureException($failure, cause: $cause)';
}
