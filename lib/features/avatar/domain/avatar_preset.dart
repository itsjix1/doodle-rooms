/// The pictures anyone can pick, drawn in code (see `avatar_presets.dart`).
///
/// [id] is what the server stores. Its list is `avatar_preset_ids()` in
/// `supabase/migrations/*_avatars.sql`: a new design needs a migration first,
/// and an id is never reused for another design.
enum AvatarPreset {
  faceSmile('face_smile'),
  faceWink('face_wink'),
  faceLaugh('face_laugh'),
  faceCool('face_cool'),
  faceSleepy('face_sleepy'),
  faceSurprised('face_surprised'),
  faceShy('face_shy'),
  faceTongue('face_tongue'),
  cat('animal_cat'),
  bear('animal_bear'),
  bunny('animal_bunny'),
  fox('animal_fox'),
  panda('animal_panda'),
  frog('animal_frog'),
  chick('animal_chick'),
  penguin('animal_penguin'),
  owl('animal_owl'),
  fish('animal_fish'),
  star('shape_star'),
  heart('shape_heart'),
  flower('shape_flower'),
  sun('shape_sun'),
  moon('shape_moon'),
  cloud('shape_cloud');

  const AvatarPreset(this.id);

  final String id;

  /// Null for a design this version of the app does not have.
  static AvatarPreset? fromId(Object? id) =>
      values.where((preset) => preset.id == id).firstOrNull;
}
