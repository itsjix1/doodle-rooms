import '../domain/post.dart';

/// The avatars of community posts, by their key.
///
/// The server sends each avatar once per response and names it by a hash of
/// its content, so what is known under a key never changes: it is read once,
/// and every credit with the key shares it.
class AvatarBook {
  AvatarBook({this.capacity = 200});

  /// Beyond it, the ones that were not needed for the longest time go.
  final int capacity;

  /// The least recently needed first.
  final Map<String, CreditAvatar> _avatars = {};

  /// Learns the `avatars` of a response, and returns how to look up those its
  /// credits refer to.
  CreditAvatar? Function(String key) read(Map<String, dynamic> json) {
    // A page has its own copy: trimming must not take any of it away.
    final page = <String, CreditAvatar>{};
    for (final MapEntry(:key, :value) in json.entries) {
      final avatar =
          _avatars.remove(key) ??
          CreditAvatar.fromJson(Map<String, dynamic>.from(value as Map));
      _avatars[key] = page[key] = avatar;
    }
    while (_avatars.length > capacity) {
      _avatars.remove(_avatars.keys.first);
    }
    return (key) => page[key] ?? _avatars[key];
  }
}
