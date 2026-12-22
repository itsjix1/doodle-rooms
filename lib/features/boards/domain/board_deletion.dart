import 'package:flutter/foundation.dart';

import 'board.dart';

/// Days the members have to answer a request to delete their board; matches
/// the database.
const int kBoardDeletionDays = 7;

/// An open request to delete a board for everyone. It needs a yes from every
/// member; the first no ends it.
@immutable
class BoardDeletionRequest {
  const BoardDeletionRequest({
    required this.id,
    required this.startedBy,
    required this.expiresAt,
    required this.votes,
  });

  factory BoardDeletionRequest.fromJson(Map<String, dynamic> json) =>
      BoardDeletionRequest(
        id: json['id'] as String,
        startedBy: json['started_by'] as String?,
        expiresAt: DateTime.parse(json['expires_at'] as String),
        votes: {
          for (final userId in json['votes'] as List<dynamic>) userId as String,
        },
      );

  final String id;

  /// Null when they deleted their account.
  final String? startedBy;
  final DateTime expiresAt;

  /// User ids of those who said yes, whoever asked included.
  final Set<String> votes;

  /// Whether the board is deleted at once when [userId] is no member any
  /// more, because all the others said yes.
  bool waitsOnlyFor(String userId, List<BoardMember> members) {
    final others = members.where((m) => m.userId != userId);
    return others.isNotEmpty && others.every((m) => votes.contains(m.userId));
  }
}

/// What the server answers to a request or a vote.
@immutable
class BoardDeletionState {
  const BoardDeletionState({required this.deleted, this.request});

  factory BoardDeletionState.fromJson(Map<String, dynamic> json) =>
      BoardDeletionState(
        deleted: json['deleted'] as bool,
        request: switch (json['request']) {
          final Map<dynamic, dynamic> request => BoardDeletionRequest.fromJson(
            Map<String, dynamic>.from(request),
          ),
          _ => null,
        },
      );

  /// The board is gone: that was the last yes, or its only member asked.
  final bool deleted;

  /// Null when nobody asks for it (any more).
  final BoardDeletionRequest? request;
}
