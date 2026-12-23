import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../boards/domain/board.dart';
import '../../boards/domain/board_failure.dart';
import '../../canvas/domain/canvas_space.dart';
import '../../live/application/board_live_session.dart';
import '../../live/domain/live_protocol.dart';
import '../data/board_items_repository.dart';
import '../data/image_processor.dart';
import '../data/media_cache.dart';
import '../data/media_repository.dart';
import '../domain/board_item.dart';

enum ItemsLoadState { loading, ready, failed }

/// What one finger does on a scrapbook.
enum ScrapbookMode { draw, arrange }

/// An item added here that the server does not have yet.
class PendingItem {
  PendingItem._(this._item, this._bytes);

  BoardItem _item;
  BoardItem get item => _item;

  /// The file to upload; null for a note.
  final Uint8List? _bytes;
  bool _uploaded = false;

  double _progress = 0;

  /// How much of the image was uploaded, 0 to 1.
  double get progress => _progress;

  BoardFailure? _failure;

  /// Why adding it stopped; null while it is being added.
  BoardFailure? get failure => _failure;
  bool get failed => _failure != null;
}

class _RemoteLock {
  _RemoteLock(this.userId);

  final String userId;
  Timer? expiry;
}

class _Signal extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// The items (images and notes) of one scrapbook board for the signed-in
/// user: loads them, adds, moves and deletes them, and keeps them in step
/// with the other members.
///
/// - Changes show at once and are saved in the background; there is no save
///   button for items. A save that fails for lack of a connection is tried
///   again until it works. Requests carry the item's id and version, so
///   repeating one is harmless, and the last change wins.
/// - A new item is sent to the others only after the server has it; for an
///   image that is after its file was uploaded.
/// - While an item is being moved here, the others get its position every
///   [moveInterval] and cannot grab it ([ItemLockMessage]). A lock runs out
///   [lockTimeout] after the last message about it, so a lost connection
///   never leaves an item stuck. When two members grab the same item at the
///   same moment, the one with the lower user id keeps it, on every device.
/// - On every (re)join the items are read from the server again, which
///   repairs whatever was missed. That also happens when a message shows
///   that an earlier one got lost (a version was skipped, or the item is not
///   known).
///
/// Other members' messages are checked against the same rules the server has:
/// only the author changes the text of a note, and only the author or an
/// admin deletes an item. Anything else is settled by asking the server.
///
/// Notifies its listeners when items, the selection or the mode change, and
/// [paintSignal] on every movement.
class ScrapbookSession extends ChangeNotifier implements LiveItemsListener {
  ScrapbookSession({
    required this.boardId,
    required this.userId,
    required this._repository,
    required this._media,
    required this._cache,
    this.onFailure,
    this._readOnly = false,
    this.moveInterval = const Duration(milliseconds: 100),
    this.lockTimeout = const Duration(seconds: 5),
    this.lockRefresh = const Duration(seconds: 2),
    this.retryDelay = const Duration(seconds: 2),
    this.maxRetryDelay = const Duration(seconds: 30),
    String Function()? newId,
  }) : _newId = newId ?? const Uuid().v4;

  final String boardId;
  final String userId;
  final BoardItemsRepository _repository;
  final MediaRepository _media;
  final MediaCache _cache;

  /// Something the user did could not be saved.
  final void Function(BoardFailure failure)? onFailure;

  /// Time between two positions sent while moving (about 15 a second).
  final Duration moveInterval;
  final Duration lockTimeout;

  /// How often a lock is repeated while the item is held still.
  final Duration lockRefresh;

  /// Wait before the first retry; doubles up to [maxRetryDelay].
  final Duration retryDelay;
  final Duration maxRetryDelay;
  final String Function() _newId;

  /// Attempts to add an item before the user is asked to try again.
  static const int _addAttempts = 3;

  BoardLiveSession? _live;
  bool _closed = false;
  bool _readOnly;

  /// True for a finished board: the items can be looked at only.
  bool get readOnly => _readOnly;

  ItemsLoadState _loadState = ItemsLoadState.loading;
  ItemsLoadState get loadState => _loadState;

  ScrapbookMode _mode = ScrapbookMode.draw;
  ScrapbookMode get mode => _mode;

  /// Items as the server has them, plus this user's changes still being
  /// saved.
  final Map<String, BoardItem> _items = {};
  final Map<String, PendingItem> _adding = {};
  List<BoardItem>? _sorted;

  /// Deleted during this visit: late messages do not bring them back.
  final Set<String> _deleted = {};

  Set<String> _admins = {};

  final _Signal _paint = _Signal();

  /// Fires when an item moves, here or on another device.
  Listenable get paintSignal => _paint;

  /// Every item from back to front, new ones still being added included.
  List<BoardItem> get items => _sorted ??= List.unmodifiable(
    [..._items.values, for (final p in _adding.values) p.item]..sort((a, b) {
      final byZ = a.z.compareTo(b.z);
      return byZ != 0 ? byZ : a.id.compareTo(b.id);
    }),
  );

  BoardItem? itemOf(String id) => _items[id] ?? _adding[id]?.item;

  /// The item as being added here; null once the server has it.
  PendingItem? pendingOf(String id) => _adding[id];

  bool get isAdding => _adding.isNotEmpty;

  int get imageCount => items.where((item) => item.isImage).length;

  String? _selectedId;
  BoardItem? get selected => _selectedId == null ? null : itemOf(_selectedId!);

  /// Admins delete any item, everyone else their own.
  bool canDelete(BoardItem item) =>
      !_readOnly && (item.authorId == userId || _admins.contains(userId));

  bool canEdit(BoardItem item) =>
      !_readOnly &&
      item.authorId == userId &&
      item.content is NoteContent &&
      !_adding.containsKey(item.id);

  // --- Loading -------------------------------------------------------------

  /// Something happened on the live channel while the items were loading.
  bool _missedWhileLoading = false;

  Future<void> load() async {
    _loadState = ItemsLoadState.loading;
    _missedWhileLoading = false;
    notifyListeners();
    try {
      final items = await _repository.fetchItems(boardId);
      if (_closed) return;
      _items
        ..clear()
        ..addEntries(items.map((item) => MapEntry(item.id, item)));
      _loadState = ItemsLoadState.ready;
    } on BoardFailureException {
      if (_closed) return;
      _loadState = ItemsLoadState.failed;
    }
    _changed();
    if (_missedWhileLoading) unawaited(_repair());
  }

  void _changed() {
    _sorted = null;
    if (_selectedId != null && itemOf(_selectedId!) == null) {
      _selectedId = null;
    }
    notifyListeners();
    _paint.ping();
  }

  /// Who is on the board now, for the rules about admins.
  void updateMembers(List<BoardMember> members) {
    final admins = {
      for (final m in members)
        if (m.isAdmin) m.userId,
    };
    if (setEquals(admins, _admins)) return;
    _admins = admins;
    if (!_closed) notifyListeners();
  }

  // --- Lifecycle -----------------------------------------------------------

  /// Connects the items to the live channel; null when it closed.
  void attachLive(BoardLiveSession? live) {
    _live = live;
    if (live != null) return;
    for (final id in _locks.keys.toList()) {
      _dropLock(id);
    }
    _paint.ping();
  }

  /// The board finished: nothing can be changed any more.
  void finish() {
    if (_readOnly) return;
    _cancelDrag(announce: false);
    _readOnly = true;
    _mode = ScrapbookMode.draw;
    _selectedId = null;
    _adding.clear();
    _changed();
    // The last changes of the others may still have been on their way.
    unawaited(_repair());
  }

  @override
  void dispose() {
    // An item still held stays where it is now. Saves that are on their way
    // still finish; nobody here is told.
    release();
    _closed = true;
    _live = null;
    _moveTimer?.cancel();
    _lockTimer?.cancel();
    _repairRetry?.cancel();
    for (final lock in _locks.values) {
      lock.expiry?.cancel();
    }
    _locks.clear();
    for (final wait in List.of(_waits)) {
      wait.wake();
    }
    _paint.dispose();
    super.dispose();
  }

  // --- Mode and selection --------------------------------------------------

  void setMode(ScrapbookMode mode) {
    if (_mode == mode || _readOnly) return;
    _mode = mode;
    if (mode == ScrapbookMode.draw) {
      _cancelDrag(announce: true);
      _selectedId = null;
    }
    notifyListeners();
    _paint.ping();
  }

  void select(String? id) {
    if (_selectedId == id) return;
    _selectedId = id;
    notifyListeners();
    _paint.ping();
  }

  // --- Moving --------------------------------------------------------------

  String? _dragId;
  ItemTransform? _dragTransform;
  Timer? _moveTimer;
  bool _moveDue = false;
  Timer? _lockTimer;

  /// Positions of items other members are moving now.
  final Map<String, ItemTransform> _remoteMoves = {};
  final Map<String, _RemoteLock> _locks = {};

  String? get draggedId => _dragId;

  /// Where [item] is right now, while it is moved here or elsewhere too.
  ItemTransform transformOf(BoardItem item) {
    if (item.id == _dragId) return _dragTransform!;
    return _remoteMoves[item.id] ?? item.transform;
  }

  /// The member moving the item now, if it is not this user.
  String? lockedBy(String id) => _locks[id]?.userId;

  /// Takes hold of an item. False when someone else is moving it, or it
  /// cannot be moved.
  bool grab(String id) {
    final item = itemOf(id);
    if (_closed || _readOnly || item == null || _dragId != null) return false;
    if (_locks.containsKey(id)) return false;
    _dragId = id;
    _dragTransform = item.transform;
    _selectedId = id;
    if (_items.containsKey(id)) {
      _send(ItemLockMessage(id));
      _lockTimer = Timer.periodic(
        lockRefresh,
        (_) => _send(ItemLockMessage(id)),
      );
    }
    notifyListeners();
    _paint.ping();
    return true;
  }

  /// Moves the item taken with [grab].
  void moveTo(ItemTransform transform) {
    if (_dragId == null || transform == _dragTransform) return;
    _dragTransform = transform;
    _paint.ping();
    _moveDue = true;
    if (_moveTimer == null) _sendMove();
  }

  /// The first movement goes out at once, the next ones every
  /// [moveInterval].
  void _sendMove() {
    final id = _dragId;
    final item = id == null ? null : _items[id];
    _moveDue = false;
    if (item != null) {
      _send(
        ItemUpsertMessage(
          item.copyWith(transform: _dragTransform),
          moving: true,
        ),
      );
    }
    _moveTimer = Timer(moveInterval, () {
      _moveTimer = null;
      if (_moveDue) _sendMove();
    });
  }

  void _endDrag() {
    _dragId = null;
    _dragTransform = null;
    _moveDue = false;
    _moveTimer?.cancel();
    _moveTimer = null;
    _lockTimer?.cancel();
    _lockTimer = null;
  }

  /// Lets go of the item where it is now, and saves that.
  void release() {
    final id = _dragId;
    final transform = _dragTransform;
    if (id == null || transform == null) return;
    _endDrag();
    final pending = _adding[id];
    if (pending != null) {
      // Saved once the server has the item (see _finishAdding).
      pending._item = pending._item.copyWith(transform: transform);
      _changed();
      return;
    }
    final item = _items[id];
    if (item == null) return;
    if (transform != item.transform) {
      _changeAndSave(item.copyWith(transform: transform));
    }
    _send(ItemUnlockMessage(id));
    _changed();
  }

  void _cancelDrag({required bool announce}) {
    final id = _dragId;
    if (id == null) return;
    _endDrag();
    if (announce) _send(ItemUnlockMessage(id));
  }

  /// Drops the movement: the item goes back to where it was.
  void cancelDrag() {
    if (_dragId == null) return;
    _cancelDrag(announce: true);
    _changed();
  }

  // --- Saving changes --------------------------------------------------------

  final Set<String> _saving = {};
  final Set<String> _saveAgain = {};
  final List<_Wait> _waits = [];

  /// Whether changes are still on their way to the server.
  bool get isSaving => _saving.isNotEmpty;

  void _changeAndSave(BoardItem item) {
    final changed = item.copyWith(version: item.version + 1);
    _items[item.id] = changed;
    _announce(item.id);
    unawaited(_save(item.id));
  }

  Future<void> _save(String id) async {
    if (!_saving.add(id)) {
      _saveAgain.add(id);
      return;
    }
    var failures = 0;
    try {
      while (true) {
        _saveAgain.remove(id);
        final wanted = _items[id];
        if (wanted == null) return;
        try {
          final stored = await _repository.upsertItem(boardId, wanted);
          failures = 0;
          final current = _items[id];
          if (current == null) return;
          if (_saveAgain.contains(id)) {
            // Changed again meanwhile: that change comes after this one.
            if (current.version <= stored.version) {
              _items[id] = current.copyWith(version: stored.version + 1);
            }
            continue;
          }
          if (_closed) return;
          if (identical(current, wanted) || stored.version >= current.version) {
            _items[id] = stored;
            _touched.add(id);
            _changed();
          }
          // The others were told before the server answered. Tell them again:
          // it may have turned out differently, and someone who has read the
          // items in between got the old state back.
          _announce(id);
          return;
        } on BoardFailureException catch (error) {
          if (_closed) return;
          if (error.failure == BoardFailure.network) {
            await _wait(failures++);
            if (_closed || _readOnly) return;
            continue;
          }
          _saveFailed(id, error.failure);
          return;
        }
      }
    } finally {
      _saving.remove(id);
      _saveAgain.remove(id);
    }
  }

  void _saveFailed(String id, BoardFailure failure) {
    if (failure == BoardFailure.itemGone) {
      _removeLocally(id);
    } else {
      // Back to what the server has.
      unawaited(Future.microtask(_repair));
    }
    onFailure?.call(failure);
  }

  Future<void> _wait(int failures) async {
    final delay = Duration(
      microseconds: math.min(
        retryDelay.inMicroseconds * (1 << math.min(failures, 10)),
        maxRetryDelay.inMicroseconds,
      ),
    );
    final wait = _Wait(delay);
    _waits.add(wait);
    await wait.future;
    _waits.remove(wait);
  }

  /// The connection is back: no need to wait any longer.
  void _retryNow() {
    for (final wait in List.of(_waits)) {
      wait.wake();
    }
  }

  // --- Adding ----------------------------------------------------------------

  /// Why nothing (or no image) can be added now; null when it can.
  BoardFailure? addFailure({required bool image}) {
    if (_readOnly) return BoardFailure.boardClosed;
    // Nothing is added before it is known what is there.
    if (_loadState != ItemsLoadState.ready) return BoardFailure.network;
    if (items.length >= kMaxBoardItems) return BoardFailure.itemLimit;
    if (image && imageCount >= kMaxBoardImages) return BoardFailure.imageLimit;
    return null;
  }

  int get _topZ => items.isEmpty ? 0 : items.last.z;

  /// New items lie near [center], a little apart so they do not hide each
  /// other, and slightly turned like on a real scrapbook page.
  ItemTransform _placeNew(Offset? center) {
    final n = items.length;
    final middle = center ?? CanvasSpace.bounds.center;
    return ItemTransform(
      center: middle + Offset((n % 5 - 2) * 36, (n % 3 - 1) * 48),
      rotation: const [-0.05, 0.04, -0.02, 0.06][n % 4],
    );
  }

  void _startAdding(BoardItem item, Uint8List? bytes) {
    final pending = PendingItem._(item, bytes);
    _adding[item.id] = pending;
    _mode = ScrapbookMode.arrange;
    _selectedId = item.id;
    _changed();
    unawaited(_add(pending));
  }

  /// Adds a note around [center]. Check [addFailure] first.
  void addNote(NoteContent content, {Offset? center}) => _startAdding(
    BoardItem(
      id: _newId(),
      authorId: userId,
      content: content,
      transform: _placeNew(center),
      z: _topZ + 1,
      version: 1,
    ),
    null,
  );

  /// Adds a photo prepared by [processImage]. Check [addFailure] first.
  void addImage(ProcessedImage image, {Offset? center}) {
    final id = _newId();
    final path = '$boardId/$id.jpg';
    unawaited(_cache.write(path, image.bytes));
    _startAdding(
      BoardItem(
        id: id,
        authorId: userId,
        content: ImageContent(
          path: path,
          width: image.width,
          height: image.height,
        ),
        transform: _placeNew(center),
        z: _topZ + 1,
        version: 1,
      ),
      image.bytes,
    );
  }

  /// The image of a pending item, before it can be downloaded.
  Uint8List? pendingBytes(String path) {
    for (final p in _adding.values) {
      if (p.item.content case ImageContent(path: final own) when own == path) {
        return p._bytes;
      }
    }
    return null;
  }

  Future<void> _add(PendingItem pending) async {
    bool current() => !_closed && identical(_adding[pending.item.id], pending);
    final failure = await _tryAdd(pending, current);
    if (failure == null || !current()) return;
    pending._failure = failure;
    _changed();
    onFailure?.call(failure);
  }

  Future<BoardFailure?> _tryAdd(
    PendingItem pending,
    bool Function() current,
  ) async {
    final bytes = pending._bytes;
    final content = pending.item.content;
    if (bytes != null && content is ImageContent && !pending._uploaded) {
      final failure = await _attempts(current, () async {
        try {
          await _media.upload(
            content.path,
            bytes,
            onProgress: (progress) {
              if (!current()) return;
              pending._progress = progress;
              _paint.ping();
            },
          );
        } on BoardFailureException catch (error) {
          // Refused: there is no room, or the file is there already and
          // takes the last place itself. Adding the item will tell.
          if (error.failure != BoardFailure.uploadRefused) rethrow;
        }
      });
      if (failure != null) return failure;
      pending._uploaded = true;
    }

    final sent = pending.item;
    BoardItem? stored;
    final failure = await _attempts(current, () async {
      stored = await _repository.upsertItem(boardId, sent);
    });
    if (failure != null) {
      if (failure != BoardFailure.uploadRefused) return failure;
      // The file is not there: upload it again next time.
      pending._uploaded = false;
      return imageCount > kMaxBoardImages ? BoardFailure.imageLimit : failure;
    }
    if (stored case final stored? when current()) {
      _finishAdding(pending, sent, stored);
    }
    return null;
  }

  Future<BoardFailure?> _attempts(
    bool Function() current,
    Future<void> Function() action,
  ) async {
    for (var attempt = 1; ; attempt++) {
      try {
        await action();
        return null;
      } on BoardFailureException catch (error) {
        if (error.failure != BoardFailure.network || attempt == _addAttempts) {
          return error.failure;
        }
      }
      await _wait(attempt - 1);
      if (!current()) return null;
    }
  }

  void _finishAdding(PendingItem pending, BoardItem sent, BoardItem stored) {
    _adding.remove(stored.id);
    _items[stored.id] = stored;
    _announce(stored.id);
    // Moved here while it was being added.
    if (pending.item.transform != sent.transform) {
      _changeAndSave(stored.copyWith(transform: pending.item.transform));
    }
    if (_dragId == stored.id) _send(ItemLockMessage(stored.id));
    _changed();
  }

  /// Tries again to add an item that failed.
  void retryAdding(String id) {
    final pending = _adding[id];
    if (pending == null || !pending.failed || _closed) return;
    pending
      .._failure = null
      .._progress = 0;
    _changed();
    unawaited(_add(pending));
  }

  /// Gives up on an item that could not be added.
  void discardAdding(String id) {
    final pending = _adding[id];
    if (pending == null || !pending.failed) return;
    if (_dragId == id) _endDrag();
    _adding.remove(id);
    if (pending.item.content case ImageContent(:final path)) {
      unawaited(_cache.remove(path));
      if (pending._uploaded) _media.delete(path).ignore();
    }
    _changed();
  }

  // --- Changing ----------------------------------------------------------------

  void editNote(String id, NoteContent content) {
    final item = _items[id];
    if (_closed || item == null || !canEdit(item)) return;
    if (item.content == content) return;
    _changeAndSave(item.copyWith(content: content));
    _changed();
  }

  Future<void> reorder(String id, ItemOrder to) async {
    final item = _items[id];
    if (_closed || _readOnly || item == null) return;
    if (_locks.containsKey(id)) return;
    final others = items.where((other) => other.id != id);
    if (others.isEmpty) return;
    final z = switch (to) {
      ItemOrder.front => others.last.z + 1,
      ItemOrder.back => others.first.z - 1,
    };
    if (to == ItemOrder.front ? item.z >= z : item.z <= z) return;
    _items[id] = item.copyWith(z: z);
    _changed();
    try {
      final stored = await _repository.reorderItem(boardId, id, to);
      final current = _items[id];
      if (_closed || current == null) return;
      if (_saving.contains(id)) {
        // A movement is being saved right now, and may have come too late
        // for the version the server has since given the item: save it again.
        _items[id] = current.copyWith(
          z: stored.z,
          version: math.max(current.version, stored.version + 1),
        );
        _saveAgain.add(id);
      } else {
        _items[id] = stored.version >= current.version
            ? stored
            : current.copyWith(z: stored.z);
      }
      _touched.add(id);
      _announce(id);
      _changed();
    } on BoardFailureException catch (error) {
      if (_closed) return;
      if (_items[id] case final current?) {
        _items[id] = current.copyWith(z: item.z);
      }
      if (error.failure == BoardFailure.itemGone) _removeLocally(id);
      _changed();
      onFailure?.call(error.failure);
    }
  }

  Future<void> delete(String id) async {
    final item = _items[id];
    if (_closed || item == null || !canDelete(item)) return;
    if (_locks.containsKey(id)) return;
    _cancelDrag(announce: true);
    _removeLocally(id);
    try {
      await _repository.deleteItem(boardId, id);
    } on BoardFailureException catch (error) {
      if (_closed) return;
      _deleted.remove(id);
      _items[id] = item;
      _changed();
      onFailure?.call(error.failure);
      return;
    }
    _announce(id);
    if (item.content case ImageContent(:final path)) {
      // Right away when possible; otherwise the hourly cleanup does it.
      _media.delete(path).ignore();
    }
  }

  void _removeLocally(String id) {
    final item = _items.remove(id);
    _deleted.add(id);
    if (_dragId == id) _endDrag();
    _dropLock(id);
    if (item?.content case ImageContent(:final path)) {
      unawaited(_cache.remove(path));
    }
    _changed();
  }

  // --- Live --------------------------------------------------------------------

  /// Items whose last change or removal the others were not told about,
  /// because the channel was down. They hear it after the next join.
  final Set<String> _unannounced = {};

  bool _send(LiveItemMessage message) => _live?.sendItem(message) ?? false;

  /// Tells the others how the item [id] is now, or that it was deleted.
  void _announce(String id) {
    final item = _items[id];
    if (item == null && !_deleted.contains(id)) return;
    final sent = _send(
      item == null ? ItemRemoveMessage(id) : ItemUpsertMessage(item),
    );
    sent ? _unannounced.remove(id) : _unannounced.add(id);
  }

  @override
  void liveJoined() {
    if (_closed || _readOnly) return;
    _retryNow();
    switch (_loadState) {
      case ItemsLoadState.loading:
        _missedWhileLoading = true;
      case ItemsLoadState.failed:
        unawaited(load());
        return;
      case ItemsLoadState.ready:
        break;
    }
    if (_dragId case final id? when _items.containsKey(id)) {
      _send(ItemLockMessage(id));
    }
    for (final id in _unannounced.toList()) {
      if (!_saving.contains(id)) _announce(id);
    }
    unawaited(_repair());
  }

  @override
  void liveSyncRequested(String sender) {
    if (_dragId case final id? when _items.containsKey(id)) {
      _send(ItemLockMessage(id));
    }
    // They may have changed something while they were not connected, and
    // have closed the app since.
    if (!_closed && !_readOnly) unawaited(_repair());
  }

  @override
  void liveMembersLeft(Set<String> userIds) {
    final held = [
      for (final MapEntry(:key, :value) in _locks.entries)
        if (userIds.contains(value.userId)) key,
    ];
    held.forEach(_dropLock);
    if (held.isNotEmpty) _paint.ping();
    // Someone who deleted their account took their photos with them.
    if (!_closed && !_readOnly) unawaited(_repair());
  }

  @override
  void liveItemMessage(String sender, LiveItemMessage message) {
    if (_closed || _readOnly) return;
    if (_loadState != ItemsLoadState.ready) {
      _missedWhileLoading = true;
      return;
    }
    switch (message) {
      case ItemUpsertMessage(:final item, moving: true):
        _onRemoteMove(sender, item);
      case ItemUpsertMessage(:final item):
        _onRemoteChange(sender, item);
      case ItemRemoveMessage(:final itemId):
        final item = _items[itemId];
        if (item == null) return;
        if (item.authorId == sender || _admins.contains(sender)) {
          _touched.add(itemId);
          _removeLocally(itemId);
        } else {
          unawaited(_repair());
        }
      case ItemLockMessage(:final itemId):
        _onRemoteLock(sender, itemId);
      case ItemUnlockMessage(:final itemId):
        if (_locks[itemId]?.userId == sender) {
          _dropLock(itemId);
          _paint.ping();
        }
    }
  }

  /// Whether [sender] may hold the item now, as far as this device knows.
  bool _takeLock(String sender, String id) {
    if (!_items.containsKey(id)) return false;
    if (_dragId == id) {
      if (sender.compareTo(userId) > 0) {
        // This user has it; the sender lets go when they hear it.
        _send(ItemLockMessage(id));
        return false;
      }
      _endDrag();
      _changed();
    }
    final existing = _locks[id];
    if (existing != null && existing.userId != sender) {
      // Both grabbed it at once: the same rule as above.
      if (sender.compareTo(existing.userId) > 0) return false;
      _dropLock(id);
    }
    final lock = _locks.putIfAbsent(id, () => _RemoteLock(sender));
    lock.expiry?.cancel();
    lock.expiry = Timer(lockTimeout, () {
      _dropLock(id);
      _paint.ping();
    });
    return true;
  }

  void _dropLock(String id) {
    _locks.remove(id)?.expiry?.cancel();
    _remoteMoves.remove(id);
  }

  void _onRemoteLock(String sender, String id) {
    if (_takeLock(sender, id)) _paint.ping();
  }

  void _onRemoteMove(String sender, BoardItem item) {
    if (!_takeLock(sender, item.id)) return;
    _remoteMoves[item.id] = item.transform;
    _paint.ping();
  }

  void _onRemoteChange(String sender, BoardItem item) {
    final id = item.id;
    if (item.content case ImageContent(:final path)
        when !path.startsWith('$boardId/')) {
      return;
    }
    final known = _items[id];
    if (known == null) {
      if (_deleted.contains(id) || _adding.containsKey(id)) return;
      if (item.authorId != sender || _items.length >= kMaxBoardItems) {
        unawaited(_repair());
        return;
      }
      _touched.add(id);
      _items[id] = item;
      _changed();
      return;
    }
    if (item.version < known.version) return;
    final content = item.content;
    final contentOk =
        content == known.content ||
        (content is NoteContent &&
            known.content is NoteContent &&
            sender == known.authorId);
    _touched.add(id);
    _items[id] = known.copyWith(
      content: contentOk ? content : null,
      transform: item.transform,
      z: item.z,
      version: item.version,
    );
    _remoteMoves.remove(id);
    _changed();
    // A change in between never arrived, or this one is not allowed.
    if (!contentOk || item.version > known.version + 1) unawaited(_repair());
  }

  // --- Gap repair --------------------------------------------------------------

  bool _repairing = false;
  bool _repairAgain = false;
  Timer? _repairRetry;

  /// Items changed by a message or saved while the server was being asked:
  /// its answer may be older than they are.
  final Set<String> _touched = {};

  /// Reads the items again and takes over what the server has, except for
  /// changes that are newer than its answer.
  Future<void> _repair() async {
    if (_closed || _loadState != ItemsLoadState.ready) return;
    if (_repairing) {
      _repairAgain = true;
      return;
    }
    _repairing = true;
    _repairRetry?.cancel();
    try {
      do {
        _repairAgain = false;
        _touched.clear();
        final before = _items.keys.toSet();
        final rows = await _repository.fetchItems(boardId);
        if (_closed) return;
        _merge(before, rows);
      } while (_repairAgain && !_closed);
    } on BoardFailureException catch (error) {
      if (!_closed && error.failure == BoardFailure.network) {
        _repairRetry = Timer(retryDelay, () => unawaited(_repair()));
      }
    } finally {
      _repairing = false;
    }
  }

  void _merge(Set<String> before, List<BoardItem> rows) {
    final ids = <String>{};
    for (final row in rows) {
      ids.add(row.id);
      if (_deleted.contains(row.id) || _adding.containsKey(row.id)) continue;
      final known = _items[row.id];
      final newer =
          known != null &&
          (_touched.contains(row.id) || _saving.contains(row.id)) &&
          known.version > row.version;
      if (!newer) _items[row.id] = row;
    }
    for (final id in before) {
      if (ids.contains(id) || _touched.contains(id)) continue;
      if (_items.containsKey(id)) _removeLocally(id);
    }
    _changed();
  }
}

/// A pause that can be cut short.
class _Wait {
  _Wait(Duration delay) {
    _timer = Timer(delay, wake);
  }

  final Completer<void> _done = Completer<void>();
  late final Timer _timer;

  Future<void> get future => _done.future;

  void wake() {
    _timer.cancel();
    if (!_done.isCompleted) _done.complete();
  }
}
