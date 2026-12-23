import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Number of suggested titles in `boardTitleIdea`: its numbered cases and
/// `other`.
const int kBoardTitleIdeaCount = 40;

/// The order in which board titles are suggested: shuffled, so that every
/// title comes once before any of them comes again.
class BoardTitleOrder {
  final List<int> _order = List.generate(kBoardTitleIdeaCount, (i) => i);
  int _next = kBoardTitleIdeaCount;

  /// The next title for `boardTitleIdea`. When all were shown, [random]
  /// shuffles them again, and the last one shown does not come first.
  int next(Random random) {
    if (_next == _order.length) {
      final last = _order.last;
      _order.shuffle(random);
      if (_order.first == last) {
        final other = 1 + random.nextInt(_order.length - 1);
        _order[0] = _order[other];
        _order[other] = last;
      }
      _next = 0;
    }
    return _order[_next++];
  }
}

/// Kept while the app runs, so opening the form again goes on with the order.
final boardTitleOrderProvider = Provider<BoardTitleOrder>(
  (ref) => BoardTitleOrder(),
);
