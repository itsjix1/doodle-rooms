import 'package:doodle_rooms/features/boards/data/boards_repository.dart';
import 'package:doodle_rooms/features/boards/domain/board.dart';
import 'package:doodle_rooms/features/boards/domain/board_failure.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/ideas/data/daily_idea_repository.dart';
import 'package:doodle_rooms/features/ideas/data/dismissed_idea_store.dart';
import 'package:doodle_rooms/features/ideas/domain/daily_idea.dart';
import 'package:doodle_rooms/features/progress/domain/progress.dart';

const ghostIdea = DailyIdea(
  day: '2026-12-22',
  mood: PromptMood.eerie,
  text: Bilingual(
    'شبح بقبعة صوف يحمل كوب قهوة دافئاً',
    'A ghost in a wool hat holding a warm cup of coffee',
  ),
);

const catIdea = DailyIdea(
  day: '2026-12-23',
  text: Bilingual('قطة تقرأ', 'A cat reading'),
);

/// The idea of the day, and boards in [boards] opened with it.
class FakeDailyIdeaRepository implements DailyIdeaRepository {
  FakeDailyIdeaRepository([this.idea]);

  /// Today's; none unless a test sets one.
  DailyIdea? idea;

  /// The boards of the app; set by `pumpApp`.
  late BoardsRepository boards;

  /// Ideas by board id.
  final Map<String, DailyIdea> ofBoards = {};

  /// Reading ideas, and opening a board, fail with these.
  BoardFailure? readFailure;
  BoardFailure? createFailure;
  int todayCalls = 0;

  @override
  Future<DailyIdea?> today() async {
    todayCalls++;
    if (readFailure case final failure?) throw BoardFailureException(failure);
    return idea;
  }

  @override
  Future<Board> createBoard({
    required DailyIdea idea,
    required String title,
    required int maxPlayers,
    required BoardVisibility visibility,
  }) async {
    if (createFailure case final failure?) {
      throw BoardFailureException(failure);
    }
    final board = await boards.createBoard(
      type: BoardType.free,
      title: title,
      maxPlayers: maxPlayers,
      visibility: visibility,
    );
    ofBoards[board.id] = idea;
    return board;
  }

  @override
  Future<DailyIdea?> ideaOfBoard(String boardId) async {
    if (readFailure case final failure?) throw BoardFailureException(failure);
    return ofBoards[boardId];
  }
}

class MemoryDismissedIdeaStore implements DismissedIdeaStore {
  /// Days by user id.
  final Map<String, String> days = {};

  @override
  Future<String?> dismissedDay(String userId) async => days[userId];

  @override
  Future<void> dismiss(String userId, String day) async => days[userId] = day;

  @override
  Future<void> forget(String userId) async => days.remove(userId);
}
