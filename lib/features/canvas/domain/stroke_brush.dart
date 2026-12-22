/// How a pen stroke is drawn, other than as a plain line.
///
/// The [id] is what a stroke names, and the reward that unlocks the brush
/// (see `supabase/migrations/*_achievements_rewards.sql`). A stroke may name a
/// brush of a newer version of the app: it is drawn as a plain line then, like
/// versions without brushes draw all of them.
enum StrokeBrush {
  dashes('brush_dashes'),
  beads('brush_beads'),
  ribbon('brush_ribbon'),
  twin('brush_twin'),
  stars('brush_stars');

  const StrokeBrush(this.id);

  final String id;

  static StrokeBrush? byId(String? id) =>
      values.where((brush) => brush.id == id).firstOrNull;
}

final RegExp _brushId = RegExp(r'^brush_[a-z_]{1,30}$');

/// [value] when it can be the id of a brush, known or not; otherwise null.
String? parseBrushId(Object? value) =>
    value is String && _brushId.hasMatch(value) ? value : null;
