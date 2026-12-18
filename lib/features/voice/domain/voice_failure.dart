/// Why voice could not start or stopped.
enum VoiceFailure {
  /// Not signed in, or the session expired.
  notAuthenticated,

  /// Not (or no longer) a member of the board.
  notAMember,

  /// The board is finished, expired or inactive.
  boardClosed,

  /// Voice is for private boards only.
  voiceNotAvailable,

  /// Too many voice tokens in a short time.
  rateLimited,

  /// No connection to the server.
  network,

  /// Anything else (the voice server refused or failed).
  unknown,
}

class VoiceFailureException implements Exception {
  const VoiceFailureException(this.failure);

  final VoiceFailure failure;

  @override
  String toString() => 'VoiceFailureException($failure)';
}

/// The failure for an error code of the "voice-token" function.
VoiceFailure voiceFailureFromCode(String? code) => switch (code) {
  'not_authenticated' || 'profile_required' => VoiceFailure.notAuthenticated,
  'not_a_member' => VoiceFailure.notAMember,
  'board_closed' => VoiceFailure.boardClosed,
  'voice_not_available' => VoiceFailure.voiceNotAvailable,
  'rate_limited' => VoiceFailure.rateLimited,
  _ => VoiceFailure.unknown,
};
