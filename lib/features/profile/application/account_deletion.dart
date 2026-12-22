import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_failure.dart';
import '../../boards/application/boards_providers.dart';
import '../../boards/data/room_tips_store.dart';
import '../../canvas/application/canvas_providers.dart';
import '../../canvas/data/draft_store.dart';
import '../../community/application/community_providers.dart';
import '../../ideas/application/daily_idea_providers.dart';
import '../../ideas/data/dismissed_idea_store.dart';
import '../../scrapbook/application/scrapbook_providers.dart';
import '../../scrapbook/data/media_cache.dart';

final accountDeletionProvider = Provider<AccountDeletion>(
  (ref) => AccountDeletion(
    auth: ref.watch(authRepositoryProvider),
    drafts: ref.watch(draftStoreProvider),
    tips: ref.watch(roomTipsStoreProvider),
    ideas: ref.watch(dismissedIdeaStoreProvider),
    media: ref.watch(mediaCacheProvider),
    thumbnails: ref.watch(thumbnailCacheProvider),
  ),
);

/// Deletes the signed-in account and everything this device keeps for it.
class AccountDeletion {
  const AccountDeletion({
    required this._auth,
    required this._drafts,
    required this._tips,
    required this._ideas,
    required this._media,
    required this._thumbnails,
  });

  final AuthRepository _auth;
  final DraftStore _drafts;
  final RoomTipsStore _tips;
  final DismissedIdeaStore _ideas;
  final MediaCache _media;
  final MediaCache _thumbnails;

  /// Throws [AuthFailureException] when the account could not be deleted;
  /// the user then stays signed in and nothing on the device changes.
  ///
  /// Once the server has deleted the account this always succeeds: signing
  /// out and cleaning the device are best effort, since there is no account
  /// left to go back to.
  Future<void> deleteAccount() async {
    final userId = _auth.currentUserId;
    if (userId == null) {
      throw const AuthFailureException(AuthFailure.notSignedIn);
    }

    try {
      await _auth.deleteMyAccount();
    } on AuthFailureException catch (error) {
      // The account is already gone: an earlier attempt worked but its
      // response was lost. Finish the job.
      if (error.failure != AuthFailure.notSignedIn) rethrow;
    }

    await _quietly(_auth.signOut);
    await _quietly(() => _drafts.clearUser(userId));
    await _quietly(() => _tips.forget(userId));
    await _quietly(() => _ideas.forget(userId));
    await _quietly(_media.clear);
    await _quietly(_thumbnails.clear);
  }

  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // Best effort, see [deleteAccount].
    }
  }
}
