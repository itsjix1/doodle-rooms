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

  /// All members agreed to delete the board, and it is gone.
  boardDeleted,

  /// Only a board that is over can be taken off the list.
  boardStillLive,

  /// The user is alone on the board and has to confirm that asking for its
  /// deletion deletes it.
  deletionConfirmAlone,

  /// Another member's request to delete the board is open already.
  deletionPending,

  /// The user asked a short while ago; see [BoardFailureException.retryAfter].
  deletionCooldown,

  /// The request was cancelled or has expired.
  deletionNotPending,
  notAdmin,

  /// The member being promoted or removed already left.
  memberNotFound,
  cannotRemoveSelf,

  /// The board has as many strokes as it can hold.
  strokeLimit,

  /// The server refused the drawing as malformed (an app bug, not
  /// something the user can fix).
  invalidDrawing,

  /// A stroke has a brush the user has not unlocked.
  brushLocked,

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

  // Challenge boards:

  /// Someone else was faster: the round is already in another phase.
  roundMoved,

  /// The round ended before the strokes arrived.
  roundTimeOver,

  /// The round has as many ideas as it can have.
  candidateLimit,

  /// No idea left for this mood.
  noPromptAvailable,
  invalidIdea,
  notEnoughMembers,

  /// More time can only be asked for at the end of a team round, once.
  extensionNotAvailable,

  /// The user gave this badge to another drawing.
  badgeAlreadyGiven,

  /// The board played all of its rounds.
  roundLimit,

  // Community:

  /// This kind of work cannot be published, or it is someone else's.
  notPublishable,

  /// The board or the round is not finished yet.
  workNotFinished,

  /// There is nothing on the drawing.
  emptyWork,
  alreadyPublished,

  /// It was withdrawn, and stays out of the community.
  workWithdrawn,

  /// As many posts as a day allows; see [BoardFailureException.retryAfter].
  publishLimit,

  /// A moderator blocked this user from publishing and reporting.
  publishBanned,

  /// The post was withdrawn, or is hidden.
  postNotFound,

  /// The user has no part in the post.
  notCredited,

  /// The post has a title already, or can have none any more.
  titleNotAvailable,

  /// The user has a part in the post: they can withdraw it instead.
  ownPost,
  alreadyReported,

  /// As many reports as a day allows; see [BoardFailureException.retryAfter].
  reportLimit,

  // Achievements and rewards:

  /// The user has not unlocked it.
  rewardLocked,

  /// The profile shows as many achievements as it can.
  showcaseLimit,

  // Ideas of the day and weekly events:

  /// The idea is from an earlier day.
  ideaNotAvailable,

  /// The week of the event has ended.
  eventOver,

  // Friends and invites:

  /// Nobody has this name, or they cannot be asked. The server does not say
  /// which.
  userUnavailable,

  /// Too many names that do not exist; see
  /// [BoardFailureException.retryAfter].
  tooManyLookups,

  /// Too many searches for people; see [BoardFailureException.retryAfter].
  tooManySearches,

  /// As many requests as a day allows; see
  /// [BoardFailureException.retryAfter].
  requestLimit,
  cannotAddSelf,
  alreadyFriends,

  /// This user blocked them.
  userBlocked,

  /// This user has as many friends as they can have, or the other one has.
  friendLimit,
  friendLimitOther,

  /// The request was cancelled or answered already.
  requestNotFound,
  notFriends,
  alreadyMember,

  /// An admin removed them: only an admin can invite them again.
  removedByAdmin,

  /// The invite has ended.
  inviteNotFound,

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
