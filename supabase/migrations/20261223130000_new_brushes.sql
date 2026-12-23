-- New brushes: dip pen, pencil, soft dip pen and airbrush take the places of
-- dashes, beads, ribbon and twin line, and are unlocked the same way. The
-- stars stay as they are.
--
-- The app draws the brushes by their id, so the new ones have ids of their
-- own. No published version of the app had the four old ones; they are deleted.
-- As a precaution, a stroke that still names one becomes a plain line, which
-- is what version 1.3.1 draws anyway.
--
-- What is unlocked is read from the level and from user_achievements (see
-- reward_unlocked()), so whoever had unlocked an old brush has the new one in
-- its place at once. The names are also in the texts of the app (brushDip to
-- brushStars).
--
-- It fails, and changes nothing, when one of the four old brushes is missing,
-- or when rounds_10 does not unlock brush_ribbon.

do $$
declare
  c_old constant text[] := array[
    'brush_dashes', 'brush_beads', 'brush_ribbon', 'brush_twin'
  ];
  v_count integer;
begin
  -- In the places of the old ones, before the stars.
  insert into public.rewards (position, id, kind, unlock_level, name_ar, name_en) values
    (21, 'brush_dip', 'brush', 2, 'ريشة حبر', 'Dip pen'),
    (22, 'brush_pencil', 'brush', 5, 'قلم رصاص', 'Pencil'),
    (23, 'brush_dip_soft', 'brush', null, 'ريشة ناعمة', 'Soft dip pen'),
    (24, 'brush_spray', 'brush', 8, 'بخّاخ', 'Airbrush');

  -- Before the delete: achievements reference their reward.
  update public.achievements a
  set reward_id = 'brush_dip_soft'
  where a.id = 'rounds_10' and a.reward_id = 'brush_ribbon';

  get diagnostics v_count = row_count;
  if v_count <> 1 then
    raise exception 'expected rounds_10 with the reward brush_ribbon in public.achievements, found %', v_count;
  end if;

  delete from public.rewards r
  where r.id = any (c_old) and r.kind = 'brush';

  get diagnostics v_count = row_count;
  if v_count <> 4 then
    raise exception 'expected 4 old brushes in public.rewards, found %', v_count;
  end if;

  update public.board_strokes s
  set brush = null
  where s.brush = any (c_old);
end;
$$;
