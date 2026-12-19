import '../data/voice_token_repository.dart';
import '../domain/voice_failure.dart';

/// Takes [userId], just removed from the board, out of its voice room.
///
/// Tries again after each of [retryDelays], because until this works the
/// removed person may still hear the others. True when it worked.
Future<bool> kickFromVoice(
  VoiceTokenRepository tokens, {
  required String boardId,
  required String userId,
  List<Duration> retryDelays = const [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
  ],
}) async {
  for (var attempt = 0; ; attempt++) {
    try {
      await tokens.kick(boardId: boardId, userId: userId);
      return true;
    } on VoiceFailureException {
      if (attempt >= retryDelays.length) return false;
      await Future<void>.delayed(retryDelays[attempt]);
    }
  }
}
