import 'package:flutter/widgets.dart';

import '../../../l10n/app_localizations.dart';
import '../data/boards_repository.dart';
import '../domain/board_deletion.dart';
import '../domain/board_failure.dart';
import 'widgets/confirm_dialog.dart';

/// Asks the user to confirm, and then all members to delete [boardId]. The
/// only member of a board ([alone]) deletes it with this.
///
/// Null when the user changed their mind. Throws like [BoardsRepository].
Future<BoardDeletionState?> askToDeleteBoard(
  BuildContext context,
  BoardsRepository repository, {
  required String boardId,
  required bool alone,
}) async {
  if (!await _confirm(context, alone: alone)) return null;
  try {
    return await repository.requestDeletion(boardId, alone: alone);
  } on BoardFailureException catch (error) {
    if (error.failure != BoardFailure.deletionConfirmAlone) rethrow;
  }
  // The others left since the list was read: this is another question.
  if (!context.mounted || !await _confirm(context, alone: true)) return null;
  return repository.requestDeletion(boardId, alone: true);
}

Future<bool> _confirm(BuildContext context, {required bool alone}) {
  final l10n = AppLocalizations.of(context);
  return showConfirmDialog(
    context,
    title: alone ? l10n.deleteBoardAloneTitle : l10n.deleteBoardAskTitle,
    message: alone
        ? l10n.deleteBoardAloneMessage
        : l10n.deleteBoardAskMessage(kBoardDeletionDays),
    confirmLabel: alone ? l10n.deleteBoardConfirm : l10n.deleteBoardAskConfirm,
    destructive: true,
    cancelByDefault: true,
  );
}
