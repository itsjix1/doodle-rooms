import 'package:material_ui/material_ui.dart';
import 'package:vector_graphics/vector_graphics.dart';

/// The decorations around an avatar. The [id] is that of the reward (see
/// `supabase/migrations/*_avatar_frames.sql`), and of the picture in
/// `assets/frames`. What a frame looks like has changed since it got its id.
enum AvatarFrame {
  pencil('frame_pencil'),
  dots('frame_dots'),
  petals('frame_petals'),
  sun('frame_sun'),
  zigzag('frame_zigzag'),
  scallop('frame_scallop'),
  confetti('frame_confetti'),
  aurora('frame_aurora'),
  bunting('frame_bunting'),
  night('frame_night'),
  roses('frame_roses');

  const AvatarFrame(this.id);

  final String id;

  /// An SVG in the repository, compiled by the build.
  String get asset => 'assets/frames/$id.svg';

  /// Null for no frame, and for one of a newer version of the app.
  static AvatarFrame? byId(String? id) =>
      values.where((frame) => frame.id == id).firstOrNull;

  /// The frame to draw around an avatar of [avatarSize]. Null also for a small
  /// one, where nobody could see what it is.
  static AvatarFrame? shown(String? id, double avatarSize) =>
      avatarSize < kMinFramedAvatar ? null : byId(id);
}

/// The smallest avatar with a frame.
const double kMinFramedAvatar = 32;

/// The size of a frame, as a part of that of the avatar. Same centre.
const double kAvatarFrameScale = 1.45;

/// How far a frame reaches beyond each side of an avatar of [avatarSize].
double avatarFrameReach(double avatarSize) =>
    avatarSize * (kAvatarFrameScale - 1) / 2;

/// The pictures of the frames. Each is read once and kept: there are few, and
/// lists show the same ones again and again.
abstract final class AvatarFramePictures {
  static final Map<AvatarFrame, PictureInfo> _pictures = {};
  static final Map<AvatarFrame, Future<void>> _loading = {};

  /// Null until [load] is done.
  static PictureInfo? of(AvatarFrame frame) => _pictures[frame];

  /// Never fails: without its picture there is no frame, and the next avatar
  /// that needs it tries again.
  static Future<void> load(AvatarFrame frame, AssetBundle bundle) =>
      _loading[frame] ??= _load(frame, bundle);

  static Future<void> _load(AvatarFrame frame, AssetBundle bundle) async {
    try {
      _pictures[frame] = await vg.loadPicture(
        AssetBytesLoader(frame.asset, assetBundle: bundle),
        null,
      );
    } on Object catch (error) {
      debugPrint('No picture of ${frame.id}: $error');
      _loading.remove(frame);
    }
  }

  @visibleForTesting
  static void clear() {
    _pictures.clear();
    _loading.clear();
  }
}

/// Draws a frame over an avatar of the size of the canvas, and beyond it by
/// [avatarFrameReach]. The same in both text directions.
class AvatarFramePainter extends CustomPainter {
  const AvatarFramePainter(this.picture);

  final PictureInfo picture;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = avatarFrameReach(size.width);
    canvas
      ..save()
      ..translate(-reach, -reach)
      ..scale(size.width * kAvatarFrameScale / picture.size.width)
      ..drawPicture(picture.picture)
      ..restore();
  }

  @override
  bool shouldRepaint(AvatarFramePainter oldDelegate) =>
      oldDelegate.picture != picture;
}
