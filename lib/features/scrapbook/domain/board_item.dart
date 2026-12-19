import 'dart:math' as math;
import 'dart:ui';

import '../../canvas/domain/canvas_space.dart';
import '../../canvas/domain/stroke.dart';

/// Limits shared with the database (see the board items migration).
const int kMaxBoardItems = 100;
const int kMaxBoardImages = 20;
const int kNoteMaxLength = 200;

/// Longest side of an uploaded image, in pixels.
const int kMaxImageSide = 1600;

/// Where an item sits on the canvas: its centre in logical units, its scale
/// and its rotation in radians.
class ItemTransform {
  /// Rounded like it is sent and saved, so every device has the same values;
  /// the centre stays on the canvas and the scale in the allowed range.
  factory ItemTransform({
    required Offset center,
    double scale = 1,
    double rotation = 0,
  }) => ItemTransform._(
    Offset(
      _round(center.dx.clamp(0.0, CanvasSpace.width), 10),
      _round(center.dy.clamp(0.0, CanvasSpace.height), 10),
    ),
    _round(scale.clamp(minScale, maxScale), 1000),
    // Four decimals, so that rounding pi stays within what the server takes.
    _round(_normalizeAngle(rotation), 10000),
  );

  const ItemTransform._(this.center, this.scale, this.rotation);

  /// Narrower than what the server accepts (0.1 to 10): smaller items could
  /// hardly be grabbed, larger ones would hide the whole canvas.
  static const double minScale = 0.25;
  static const double maxScale = 4;

  final Offset center;
  final double scale;
  final double rotation;

  static double _round(double value, int factor) =>
      (value * factor).roundToDouble() / factor;

  /// The same angle between -pi and pi.
  static double _normalizeAngle(double angle) {
    final turns = (angle + math.pi) % (2 * math.pi);
    return turns - math.pi;
  }

  /// This transform after a gesture that started with the fingers around
  /// [startFocal] and now has them around [focal] (logical units), [scaleBy]
  /// times as far apart and turned by [rotateBy].
  ItemTransform gesture({
    required Offset startFocal,
    required Offset focal,
    double scaleBy = 1,
    double rotateBy = 0,
  }) {
    final newScale = (scale * scaleBy).clamp(minScale, maxScale);
    // What the scale really changed by, so the item does not run away from
    // the fingers at the limits.
    final ratio = newScale / scale;
    final arm = (center - startFocal) * ratio;
    final cos = math.cos(rotateBy);
    final sin = math.sin(rotateBy);
    return ItemTransform(
      center:
          focal +
          Offset(arm.dx * cos - arm.dy * sin, arm.dx * sin + arm.dy * cos),
      scale: newScale,
      rotation: rotation + rotateBy,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ItemTransform &&
      other.center == center &&
      other.scale == scale &&
      other.rotation == rotation;

  @override
  int get hashCode => Object.hash(center, scale, rotation);

  @override
  String toString() => 'ItemTransform($center, x$scale, $rotation rad)';
}

/// What an item shows.
sealed class ItemContent {
  const ItemContent();

  String get kind;
  Map<String, dynamic> toJson();
}

/// A photo in the "board-media" bucket.
class ImageContent extends ItemContent {
  const ImageContent({
    required this.path,
    required this.width,
    required this.height,
  });

  /// `<board id>/<item id>.jpg` (or `.webp`).
  final String path;

  /// In pixels.
  final int width;
  final int height;

  @override
  String get kind => 'image';

  @override
  Map<String, dynamic> toJson() => {
    'path': path,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is ImageContent &&
      other.path == path &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(path, width, height);
}

enum NoteSize { small, medium, large }

/// A short text, written straight on the canvas or on a paper note.
class NoteContent extends ItemContent {
  const NoteContent({
    required this.text,
    required this.color,
    this.size = NoteSize.medium,
    this.paper = true,
  });

  final String text;
  final Color color;
  final NoteSize size;
  final bool paper;

  @override
  String get kind => 'text';

  @override
  Map<String, dynamic> toJson() => {
    'text': text,
    'color': colorToHex(color),
    'size': size.name,
    'paper': paper,
  };

  @override
  bool operator ==(Object other) =>
      other is NoteContent &&
      other.text == text &&
      other.color == color &&
      other.size == size &&
      other.paper == paper;

  @override
  int get hashCode => Object.hash(text, color, size, paper);
}

/// Note text as the server stores it: trimmed, line breaks as \n, and no
/// other control characters.
String normalizeNoteText(String text) => text
    .replaceAll(RegExp('\r\n?|\u2028|\u2029'), '\n')
    .replaceAll('\t', ' ')
    .replaceAll(RegExp('[\u0000-\u0009\u000B-\u001F\u007F-\u009F]'), '')
    .trim();

/// Characters of [text] as the server counts them (code points).
int noteLength(String text) => text.runes.length;

/// An image or a text note on a scrapbook board.
class BoardItem {
  const BoardItem({
    required this.id,
    required this.authorId,
    required this.content,
    required this.transform,
    required this.z,
    required this.version,
  });

  final String id;

  /// Null when the author deleted their account (notes only).
  final String? authorId;
  final ItemContent content;
  final ItemTransform transform;

  /// Higher is nearer to the viewer.
  final int z;

  /// Raised by the server with every change.
  final int version;

  bool get isImage => content is ImageContent;

  BoardItem copyWith({
    ItemContent? content,
    ItemTransform? transform,
    int? z,
    int? version,
  }) => BoardItem(
    id: id,
    authorId: authorId,
    content: content ?? this.content,
    transform: transform ?? this.transform,
    z: z ?? this.z,
    version: version ?? this.version,
  );

  /// As `upsert_board_item` takes it.
  Map<String, dynamic> toRpcJson() => {
    'id': id,
    'kind': content.kind,
    'x': transform.center.dx,
    'y': transform.center.dy,
    'scale': transform.scale,
    'rotation': transform.rotation,
    'version': version,
    'payload': content.toJson(),
  };

  /// As sent to the other members.
  Map<String, dynamic> toLiveJson() => {
    ...toRpcJson(),
    'author_id': authorId,
    'z': z,
  };

  /// A `board_items` row, or an item from [toLiveJson]. Null when it is not
  /// a valid item.
  static BoardItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final author = json['author_id'];
    final x = _number(json['x'], 0, CanvasSpace.width);
    final y = _number(json['y'], 0, CanvasSpace.height);
    final scale = _number(json['scale'], 0.1, 10);
    final rotation = _number(json['rotation'], -3.1416, 3.1416);
    final z = json['z'];
    final version = json['version'];
    if (id is! String || !_uuid.hasMatch(id)) return null;
    if (author is! String? || (author != null && author.length > 64)) {
      return null;
    }
    if (x == null || y == null || scale == null || rotation == null) {
      return null;
    }
    if (z is! int || z.abs() > _maxInt) return null;
    if (version is! int || version < 1 || version > _maxInt) return null;
    final content = _parseContent(json['kind'], json['payload'], id);
    if (content == null) return null;
    return BoardItem(
      id: id,
      authorId: author,
      content: content,
      transform: ItemTransform._(Offset(x, y), scale, rotation),
      z: z,
      version: version,
    );
  }

  @override
  String toString() => 'BoardItem($id, ${content.kind}, v$version, z$z)';
}

const int _maxInt = 0x7FFFFFFF;
const String _uuidPattern =
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
final RegExp _uuid = RegExp('^$_uuidPattern\$');
final RegExp _color = RegExp(r'^#[0-9A-F]{6}$');

double? _number(Object? value, double min, double max) {
  if (value is! num) return null;
  final d = value.toDouble();
  return d.isFinite && d >= min && d <= max ? d : null;
}

ItemContent? _parseContent(Object? kind, Object? payload, String itemId) {
  if (payload is! Map) return null;
  switch (kind) {
    case 'text':
      final text = payload['text'];
      final color = payload['color'];
      final size = NoteSize.values
          .where((s) => s.name == payload['size'])
          .firstOrNull;
      final paper = payload['paper'];
      if (text is! String || text.trim().isEmpty) return null;
      if (noteLength(text) > kNoteMaxLength) return null;
      if (color is! String || !_color.hasMatch(color)) return null;
      if (size == null || paper is! bool) return null;
      return NoteContent(
        text: text,
        color: colorFromHex(color),
        size: size,
        paper: paper,
      );
    case 'image':
      final path = payload['path'];
      final width = payload['width'];
      final height = payload['height'];
      if (path is! String ||
          !RegExp('^[^/]{1,64}/$itemId\\.(jpg|webp)\$').hasMatch(path)) {
        return null;
      }
      if (width is! int || width < 1 || width > kMaxImageSide) return null;
      if (height is! int || height < 1 || height > kMaxImageSide) return null;
      return ImageContent(path: path, width: width, height: height);
  }
  return null;
}
