import 'dart:math' as math;
import 'dart:ui';

import '../domain/avatar_preset.dart';

const Color _ink = Color(0xFF1E1E24);
const Color _white = Color(0xFFFFFFFF);
const Color _pink = Color(0xFFF07C9B);
const Color _mustard = Color(0xFFF5B947);
const Color _lavender = Color(0xFFB9AEF5);
const Color _orange = Color(0xFFF5913E);
const Color _teal = Color(0xFF2F7A68);
const Color _sky = Color(0xFF9AD0F2);
const Color _mint = Color(0xFF9FD8C6);
const Color _leaf = Color(0xFF8CCB76);
const Color _rose = Color(0xFFFFCBD7);
const Color _cream = Color(0xFFFFF0CF);
const Color _brown = Color(0xFFA9744F);
const Color _night = Color(0xFF3D3A6B);

/// Paints [preset] over the square (0, 0)-([side], [side]), background
/// included. Everything that matters lies inside the circle in it.
void paintAvatarPreset(Canvas canvas, AvatarPreset preset, double side) {
  canvas
    ..save()
    ..scale(side / 100);
  final draw = _Artist(canvas);
  switch (preset) {
    case AvatarPreset.faceSmile:
      draw
        ..paper(_mustard)
        ..eyes(y: 42)
        ..curve(32, 58, 50, 78, 68, 58);
    case AvatarPreset.faceWink:
      draw
        ..paper(_pink)
        ..dot(35, 42, 5)
        ..curve(58, 43, 65, 36, 72, 43)
        ..curve(34, 59, 52, 75, 68, 57);
    case AvatarPreset.faceLaugh:
      draw
        ..paper(_mint)
        ..curve(27, 44, 35, 32, 43, 44)
        ..curve(57, 44, 65, 32, 73, 44)
        ..mouth(28, 56, 72, 82)
        ..tongue(50, 77, 11, 6);
    case AvatarPreset.faceCool:
      draw
        ..paper(_orange)
        ..block(20, 34, 47, 52, 8, _ink)
        ..block(53, 34, 80, 52, 8, _ink)
        ..line([44, 40, 56, 40], width: 5)
        ..line([26, 46, 32, 39], width: 3, color: _white)
        ..line([59, 46, 65, 39], width: 3, color: _white)
        ..curve(38, 67, 54, 76, 66, 64);
    case AvatarPreset.faceSleepy:
      draw
        ..paper(_lavender)
        ..curve(26, 46, 34, 53, 42, 46)
        ..curve(56, 46, 64, 53, 72, 46)
        ..oval(43, 62, 55, 75, _ink)
        ..line([66, 18, 76, 18, 66, 30, 76, 30], width: 4)
        ..line([54, 25, 60, 25, 54, 32, 60, 32], width: 3);
    case AvatarPreset.faceSurprised:
      draw
        ..paper(_sky)
        ..dot(34, 43, 9, _white)
        ..dot(66, 43, 9, _white)
        ..dot(34, 43, 4.5)
        ..dot(66, 43, 4.5)
        ..curve(26, 27, 33, 22, 40, 26, width: 4)
        ..curve(60, 26, 67, 22, 74, 27, width: 4)
        ..oval(41, 60, 59, 82, _ink);
    case AvatarPreset.faceShy:
      draw
        ..paper(_rose)
        ..eyes(y: 45)
        ..dot(24, 58, 8, _pink)
        ..dot(76, 58, 8, _pink)
        ..curve(42, 62, 50, 70, 58, 62);
    case AvatarPreset.faceTongue:
      draw
        ..paper(_leaf)
        ..eyes(y: 40)
        ..block(48, 58, 66, 82, 9, _pink)
        ..line([57, 62, 57, 72], width: 2.5, color: const Color(0xFFC9557A))
        ..curve(28, 56, 50, 64, 72, 56);
    case AvatarPreset.cat:
      draw
        ..paper(_lavender)
        ..shape([22, 50, 24, 17, 48, 36], _orange)
        ..shape([78, 50, 76, 17, 52, 36], _orange)
        ..shape([28, 38, 29, 26, 38, 33], _rose)
        ..shape([72, 38, 71, 26, 62, 33], _rose)
        ..oval(18, 30, 82, 84, _orange)
        ..eyes(y: 54, gap: 14)
        ..shape([46, 62, 54, 62, 50, 67], _ink)
        ..curve(40, 69, 45, 74, 50, 68, width: 3)
        ..curve(50, 68, 55, 74, 60, 69, width: 3)
        ..line([10, 58, 28, 61], width: 2.5)
        ..line([10, 69, 28, 67], width: 2.5)
        ..line([90, 58, 72, 61], width: 2.5)
        ..line([90, 69, 72, 67], width: 2.5);
    case AvatarPreset.bear:
      draw
        ..paper(_mint)
        ..dot(27, 31, 12, _brown)
        ..dot(73, 31, 12, _brown)
        ..dot(27, 31, 6, _cream)
        ..dot(73, 31, 6, _cream)
        ..dot(50, 55, 32, _brown)
        ..oval(35, 55, 65, 80, _cream)
        ..eyes(y: 48, gap: 14)
        ..oval(43, 58, 57, 67, _ink)
        ..curve(43, 72, 50, 77, 57, 72, width: 3);
    case AvatarPreset.bunny:
      draw
        ..paper(_pink)
        ..oval(29, 11, 45, 54, _white)
        ..oval(55, 11, 71, 54, _white)
        ..oval(33.5, 18, 40.5, 46, _rose)
        ..oval(59.5, 18, 66.5, 46, _rose)
        ..oval(21, 36, 79, 88, _white)
        ..eyes(y: 59, gap: 14)
        ..dot(28, 70, 5, _rose)
        ..dot(72, 70, 5, _rose)
        ..oval(45.5, 65, 54.5, 71, _pink)
        ..block(45, 74, 55, 83, 2, _cream)
        ..line([50, 74, 50, 82], width: 1.5)
        ..curve(41, 73, 46, 77, 50, 72, width: 3)
        ..curve(50, 72, 54, 77, 59, 73, width: 3);
    case AvatarPreset.fox:
      draw
        ..paper(_sky)
        ..shape([19, 50, 24, 19, 46, 34], _orange)
        ..shape([81, 50, 76, 19, 54, 34], _orange)
        ..shape([27, 36, 28, 27, 36, 33], _ink)
        ..shape([73, 36, 72, 27, 64, 33], _ink)
        ..shape([18, 49, 35, 32, 65, 32, 82, 49, 50, 88], _orange)
        ..shape([20, 52, 42, 58, 50, 85], _white)
        ..shape([80, 52, 58, 58, 50, 85], _white)
        ..eyes(y: 51, gap: 14, radius: 4.5)
        ..dot(50, 82, 6);
    case AvatarPreset.panda:
      draw
        ..paper(_leaf)
        ..dot(25, 30, 12)
        ..dot(75, 30, 12)
        ..oval(17, 24, 83, 86, _white)
        ..tilted(34, 52, 9, 12, 0.5, _ink)
        ..tilted(66, 52, 9, 12, -0.5, _ink)
        ..dot(36, 50, 3.5, _white)
        ..dot(64, 50, 3.5, _white)
        ..oval(44, 62, 56, 70, _ink)
        ..curve(42, 74, 50, 79, 58, 74, width: 3);
    case AvatarPreset.frog:
      draw
        ..paper(_rose)
        ..dot(30, 32, 15, _leaf)
        ..dot(70, 32, 15, _leaf)
        ..oval(13, 34, 87, 86, _leaf)
        ..dot(30, 32, 9, _white)
        ..dot(70, 32, 9, _white)
        ..dot(31, 33, 5)
        ..dot(69, 33, 5)
        ..dot(45, 53, 1.8)
        ..dot(55, 53, 1.8)
        ..curve(28, 62, 50, 80, 72, 62)
        ..dot(22, 62, 5, _pink)
        ..dot(78, 62, 5, _pink);
    case AvatarPreset.chick:
      draw
        ..paper(_sky)
        ..curve(50, 24, 42, 10, 38, 17, color: _orange)
        ..curve(50, 24, 52, 8, 60, 14, color: _orange)
        ..dot(50, 56, 34, _mustard)
        ..tilted(17, 62, 6, 13, 0.5, _orange)
        ..tilted(83, 62, 6, 13, -0.5, _orange)
        ..eyes(y: 50, gap: 15)
        ..shape([41, 58, 59, 58, 50, 70], _orange)
        ..dot(27, 62, 5, _pink)
        ..dot(73, 62, 5, _pink);
    case AvatarPreset.penguin:
      draw
        ..paper(_mustard)
        ..oval(19, 16, 81, 100, _night)
        ..dot(38, 46, 16, _white)
        ..dot(62, 46, 16, _white)
        ..oval(29, 48, 71, 100, _white)
        ..eyes(y: 45, gap: 12)
        ..shape([41, 54, 59, 54, 50, 65], _orange);
    case AvatarPreset.owl:
      draw
        ..paper(_night)
        ..dot(20, 24, 2, _cream)
        ..dot(80, 20, 2, _cream)
        ..shape([24, 48, 24, 18, 50, 32], _brown)
        ..shape([76, 48, 76, 18, 50, 32], _brown)
        ..oval(21, 26, 79, 92, _brown)
        ..oval(34, 60, 66, 92, _cream)
        ..dot(36, 48, 14, _white)
        ..dot(64, 48, 14, _white)
        ..dot(36, 48, 7)
        ..dot(64, 48, 7)
        ..dot(38.5, 45.5, 2.2, _white)
        ..dot(66.5, 45.5, 2.2, _white)
        ..shape([44, 56, 56, 56, 50, 68], _mustard);
    case AvatarPreset.fish:
      draw
        ..paper(_teal)
        ..shape([66, 50, 90, 32, 86, 50, 90, 68], _orange)
        ..shape([38, 34, 56, 18, 62, 38], _orange)
        ..oval(14, 30, 74, 72, _mustard)
        ..curve(46, 34, 56, 51, 46, 68, color: _orange)
        ..curve(58, 39, 65, 51, 58, 64, color: _orange)
        ..dot(30, 47, 6, _white)
        ..dot(29, 47, 3.2)
        ..curve(18, 59, 25, 63, 31, 59, width: 3)
        ..dot(16, 24, 3.5, _mint)
        ..dot(25, 15, 2.5, _mint);
    case AvatarPreset.star:
      draw
        ..paper(_night)
        ..star(50, 52, 38, 19, 5, _mustard)
        ..eyes(y: 50, gap: 9, radius: 3.5)
        ..curve(43, 58, 50, 65, 57, 58, width: 3)
        ..dot(20, 26, 2.2, _cream)
        ..dot(82, 74, 2.2, _cream)
        ..dot(76, 18, 1.8, _cream);
    case AvatarPreset.heart:
      draw
        ..paper(_rose)
        ..heart(_pink)
        ..eyes(y: 46, gap: 12, radius: 4)
        ..curve(42, 56, 50, 64, 58, 56, width: 3.5);
    case AvatarPreset.flower:
      draw
        ..paper(_mint)
        ..petals(50, 50, 6, 21, 15, _white)
        ..dot(50, 50, 17, _mustard)
        ..eyes(y: 47, gap: 6, radius: 2.5)
        ..curve(44, 54, 50, 60, 56, 54, width: 2.5);
    case AvatarPreset.sun:
      draw
        ..paper(_sky)
        ..star(50, 50, 42, 29, 12, _orange)
        ..dot(50, 50, 27, _mustard)
        ..eyes(y: 46, gap: 10, radius: 3.5)
        ..curve(40, 55, 50, 66, 60, 55, width: 3.5);
    case AvatarPreset.moon:
      draw
        ..paper(_lavender)
        ..crescent(_cream)
        ..curve(27, 46, 32, 50, 37, 45, width: 3)
        ..curve(33, 62, 39, 65, 43, 60, width: 3)
        ..star(70, 36, 9, 4.5, 5, _white)
        ..star(77, 60, 5.5, 2.7, 5, _white);
    case AvatarPreset.cloud:
      draw
        ..paper(_sky)
        ..dot(31, 56, 16, _white)
        ..dot(48, 44, 20, _white)
        ..dot(68, 53, 17, _white)
        ..block(18, 52, 84, 72, 10, _white)
        ..eyes(y: 53, gap: 11, radius: 3.5)
        ..curve(43, 61, 50, 67, 57, 61, width: 3)
        ..drop(34, 84, _teal)
        ..drop(50, 88, _teal)
        ..drop(66, 84, _teal);
  }
  canvas.restore();
}

/// Simple shapes on a canvas of 100 x 100.
class _Artist {
  _Artist(this._canvas);

  final Canvas _canvas;

  static Paint _fill(Color color) => Paint()
    ..color = color
    ..isAntiAlias = true;

  static Paint _pen(Color color, double width) => Paint()
    ..color = color
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void paper(Color color) =>
      _canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), _fill(color));

  void dot(double x, double y, double radius, [Color color = _ink]) =>
      _canvas.drawCircle(Offset(x, y), radius, _fill(color));

  void eyes({required double y, double gap = 16, double radius = 5}) {
    dot(50 - gap, y, radius);
    dot(50 + gap, y, radius);
  }

  void oval(double l, double t, double r, double b, Color color) =>
      _canvas.drawOval(Rect.fromLTRB(l, t, r, b), _fill(color));

  void tilted(double x, double y, double rx, double ry, double angle, Color c) {
    _canvas
      ..save()
      ..translate(x, y)
      ..rotate(angle)
      ..drawOval(Rect.fromLTRB(-rx, -ry, rx, ry), _fill(c))
      ..restore();
  }

  void block(double l, double t, double r, double b, double radius, Color c) =>
      _canvas.drawRRect(
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius)),
        _fill(c),
      );

  /// A bent line from the first point to the last, pulled to the middle one.
  void curve(
    double x1,
    double y1,
    double cx,
    double cy,
    double x2,
    double y2, {
    double width = 5,
    Color color = _ink,
  }) => _canvas.drawPath(
    Path()
      ..moveTo(x1, y1)
      ..quadraticBezierTo(cx, cy, x2, y2),
    _pen(color, width),
  );

  void line(List<double> points, {required double width, Color color = _ink}) =>
      _canvas.drawPath(_polygon(points, close: false), _pen(color, width));

  /// A polygon with slightly rounded corners.
  void shape(List<double> points, Color color) {
    final path = _polygon(points, close: true);
    _canvas
      ..drawPath(path, _fill(color))
      ..drawPath(path, _pen(color, 3));
  }

  static Path _polygon(List<double> points, {required bool close}) => Path()
    ..addPolygon([
      for (var i = 0; i < points.length; i += 2)
        Offset(points[i], points[i + 1]),
    ], close);

  /// An open mouth: flat on top, round below.
  void mouth(double l, double t, double r, double b) => _canvas.drawPath(
    Path()
      ..moveTo(l, t)
      ..lineTo(r, t)
      ..cubicTo(r, b + 4, l, b + 4, l, t)
      ..close(),
    _fill(_ink),
  );

  void tongue(double x, double y, double rx, double ry) =>
      oval(x - rx, y - ry, x + rx, y + ry - 2, _pink);

  void star(double x, double y, double outer, double inner, int n, Color c) =>
      shape([
        for (var i = 0; i < n * 2; i++) ...[
          x + (i.isEven ? outer : inner) * math.sin(i * math.pi / n),
          y - (i.isEven ? outer : inner) * math.cos(i * math.pi / n),
        ],
      ], c);

  void petals(double x, double y, int n, double at, double radius, Color c) {
    for (var i = 0; i < n; i++) {
      final angle = i * 2 * math.pi / n;
      dot(x + at * math.sin(angle), y - at * math.cos(angle), radius, c);
    }
  }

  void heart(Color color) => _canvas.drawPath(
    Path()
      ..moveTo(50, 84)
      ..cubicTo(14, 60, 10, 42, 17, 31)
      ..cubicTo(25, 18, 43, 20, 50, 34)
      ..cubicTo(57, 20, 75, 18, 83, 31)
      ..cubicTo(90, 42, 86, 60, 50, 84)
      ..close(),
    _fill(color),
  );

  void crescent(Color color) => _canvas.drawPath(
    Path.combine(
      PathOperation.difference,
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(48, 50), radius: 34)),
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(66, 42), radius: 27)),
    ),
    _fill(color),
  );

  void drop(double x, double y, Color color) =>
      line([x, y - 4, x - 2, y + 2], width: 4, color: color);
}
