/// How a pen stroke is drawn, other than as a plain line.
///
/// The [id] is what a stroke names, and the reward that unlocks the brush
/// (see `supabase/migrations/*_new_brushes.sql`). A stroke may name a brush of
/// a newer version of the app: it is drawn as a plain line then, like versions
/// without brushes draw all of them.
enum StrokeBrush {
  /// A nib with ink: thin at both ends.
  dip('brush_dip'),

  /// Grain, thin and light at both ends.
  pencil('brush_pencil'),

  /// The dip pen with soft edges.
  dipSoft('brush_dip_soft'),

  /// A cloud of fine drops.
  spray('brush_spray'),
  stars('brush_stars');

  const StrokeBrush(this.id);

  final String id;

  static StrokeBrush? byId(String? id) =>
      values.where((brush) => brush.id == id).firstOrNull;

  /// Whether what it draws at a place depends on the way there from the start
  /// of the stroke. Such a stroke is never split, and simplified while it is
  /// drawn (see `BrushPoints`), so that it looks the same once it is finished.
  bool get followsLine => this != stars;
}

final RegExp _brushId = RegExp(r'^brush_[a-z_]{1,30}$');

/// [value] when it can be the id of a brush, known or not; otherwise null.
String? parseBrushId(Object? value) =>
    value is String && _brushId.hasMatch(value) ? value : null;
