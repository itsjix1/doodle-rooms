import 'dart:math' as math;

/// Marks at equal distances along the line through the points of a stroke,
/// its corners rounded like those of a plain line.
///
/// Points can be added at the end. The marks up to [fixedCount] stay where
/// they are then; those after it belong to the last points, whose way is not
/// known yet.
class BrushLine {
  BrushLine(this.step);

  /// Distance between two marks.
  final double step;

  final List<double> _x = [];
  final List<double> _y = [];

  /// Number of marks; the first is at the start of the line.
  int get count => _x.length;
  double x(int mark) => _x[mark];
  double y(int mark) => _y[mark];

  /// How far along the line [mark] is.
  double at(int mark) => mark * step;

  /// Length of the whole line.
  double get length => _length;

  int get fixedCount => _fixedCount;
  int _fixedCount = 0;

  // The end of the line so far.
  double _endX = 0;
  double _endY = 0;
  double _length = 0;

  // The end of what stays.
  double _fixedX = 0;
  double _fixedY = 0;
  double _fixedLength = 0;

  /// The next point to round the corner at.
  int _corner = 1;

  /// Lays the marks along [fixed] and then [tail] (flat lists of points).
  /// [fixed] may have grown since the last time but not changed; [tail] may
  /// be another one.
  void update(List<double> fixed, [List<double> tail = const []]) {
    final fixedPoints = fixed.length ~/ 2;
    final points = fixedPoints + tail.length ~/ 2;
    double value(int i) => i < fixed.length ? fixed[i] : tail[i - fixed.length];

    if (_x.isEmpty) {
      _x.add(fixed[0]);
      _y.add(fixed[1]);
      _endX = _fixedX = fixed[0];
      _endY = _fixedY = fixed[1];
      _fixedCount = 1;
    } else {
      _x.length = _y.length = _fixedCount;
      _endX = _fixedX;
      _endY = _fixedY;
      _length = _fixedLength;
    }

    void corner(int i) => _curveTo(
      value(i * 2),
      value(i * 2 + 1),
      (value(i * 2) + value(i * 2 + 2)) / 2,
      (value(i * 2 + 1) + value(i * 2 + 3)) / 2,
    );
    for (; _corner < fixedPoints - 1; _corner++) {
      corner(_corner);
    }
    _fixedX = _endX;
    _fixedY = _endY;
    _fixedLength = _length;
    _fixedCount = _x.length;

    for (var i = _corner; i < points - 1; i++) {
      corner(i);
    }
    if (points > 1) _lineTo(value(points * 2 - 2), value(points * 2 - 1));
  }

  void _curveTo(double cx, double cy, double x, double y) {
    const pieces = 12;
    final fromX = _endX;
    final fromY = _endY;
    for (var k = 1; k <= pieces; k++) {
      final t = k / pieces;
      final u = 1 - t;
      _lineTo(
        u * u * fromX + 2 * u * t * cx + t * t * x,
        u * u * fromY + 2 * u * t * cy + t * t * y,
      );
    }
  }

  void _lineTo(double x, double y) {
    final dx = x - _endX;
    final dy = y - _endY;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance > 0) {
      while (_x.length * step <= _length + distance) {
        final t = (_x.length * step - _length) / distance;
        final markX = _endX + dx * t;
        final markY = _endY + dy * t;
        _x.add(markX);
        _y.add(markY);
      }
    }
    _length += distance;
    _endX = x;
    _endY = y;
  }

  /// Length of the line through [points], without any marks.
  static double lengthOf(List<double> points) =>
      (BrushLine(double.infinity)..update(points)).length;
}

/// Leaves marks out of a line that would have more than there may be.
///
/// Wider steps would move every mark whenever the line grows. Here all marks
/// keep their places and some are left out, evenly along the line: a thinner
/// [level] has the marks of the next one and a few more. A level is about 9 %
/// fewer marks, eight levels are half of them.
class BrushThinning {
  const BrushThinning(this.level);

  /// The first level at which a line of [length] with a mark every [step] has
  /// at most [most].
  factory BrushThinning.of(double length, double step, int most) {
    // Even as it is, a few more than the share may be kept.
    final room = most - 24;
    var marks = length / step + 1;
    if (marks <= most) return const BrushThinning(0);
    var level = 0;
    while (marks > room) {
      marks *= _share;
      level++;
    }
    return BrushThinning(level);
  }

  /// 2 to the power of -1/8.
  static const double _share = 0.9170040432046712;

  final int level;

  /// Only every so many marks can be kept, so the others need no place.
  int get stride => 1 << (level >> 3);

  /// Whether [mark] of those that are [stride] apart is kept.
  bool keeps(int mark) {
    final rest = level & 7;
    if (rest == 0) return true;
    // The bits of the number in reverse: any share of the numbers from 0 to 1
    // this gives belongs to marks that are spread evenly.
    var bits = mark & 0xFFFFFFFF;
    bits = ((bits >> 1) & 0x55555555) | ((bits & 0x55555555) << 1);
    bits = ((bits >> 2) & 0x33333333) | ((bits & 0x33333333) << 2);
    bits = ((bits >> 4) & 0x0F0F0F0F) | ((bits & 0x0F0F0F0F) << 4);
    bits = ((bits >> 8) & 0x00FF00FF) | ((bits & 0x00FF00FF) << 8);
    bits = (bits >> 16) | ((bits & 0xFFFF) << 16);
    return bits < _kept[rest] * 4294967296;
  }

  static const List<double> _kept = [
    1,
    0.9170040432046712,
    0.8408964152537145,
    0.7711054127039704,
    0.7071067811865476,
    0.6484197773255048,
    0.5946035575013605,
    0.5452538663326288,
  ];
}

/// How full a brush is [at] a place of a line of [length], from 0 to 1: thin
/// at the ends and full after [reach]. While the finger is down ([complete] is
/// false) only the start is thin.
double brushTaper(
  double at,
  double length,
  double reach, {
  required bool complete,
}) {
  final over = math.min(length * 0.45, reach);
  if (over <= 0) return 1;
  final start = math.min(1.0, at / over);
  final end = complete ? math.min(1.0, (length - at) / over) : 1.0;
  return math.max(0.04, math.sin(math.min(start, end) * math.pi / 2));
}

/// From 1 for a dot to 0 for a line as long as the brush is wide. Ends that
/// get thin would leave nothing of a line that short.
double brushDotness(double length, double width) =>
    length >= width ? 0 : math.sqrt(1 - math.pow(length / width, 2));
