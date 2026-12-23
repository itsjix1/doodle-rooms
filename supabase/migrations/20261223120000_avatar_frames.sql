-- New looks for the frames around avatars: new names, and two more frames.
--
-- The app draws the frames by their id. The nine frames so far keep their ids,
-- unlock levels and achievements, so whoever unlocked or wears one keeps it;
-- only their names change, to say what they show now. The names are also in the
-- texts of the app (framePencil to frameRoses).
--
-- The two new frames are what two achievements unlock that had no reward so
-- far: reactions_10 and photos_5. What is unlocked is read from
-- user_achievements (see reward_unlocked()), so whoever has one of them already
-- can wear its frame at once.
--
-- It fails, and changes nothing, when one of the nine frames or one of the two
-- achievements is missing, or when one of the two has a reward already.

do $$
declare
  v_count integer;
begin
  update public.rewards r
  set name_ar = n.name_ar, name_en = n.name_en
  from (values
    ('frame_pencil', 'شهب', 'Shooting stars'),
    ('frame_dots', 'حديقة صغيرة', 'Little garden'),
    ('frame_petals', 'زهر اللوز', 'Almond blossom'),
    ('frame_sun', 'عيون الظل', 'Shadow eyes'),
    ('frame_zigzag', 'حلقة الجماجم', 'Skull ring'),
    ('frame_scallop', 'دانتيل وفيونكة', 'Lace and bow'),
    ('frame_confetti', 'نزهة زرقاء', 'Blue picnic'),
    ('frame_aurora', 'هالة النجوم', 'Star halo'),
    ('frame_bunting', 'القطة والموج', 'Cat and wave')
  ) as n (id, name_ar, name_en)
  where r.id = n.id and r.kind = 'frame';

  get diagnostics v_count = row_count;
  if v_count <> 9 then
    raise exception 'expected 9 frames in public.rewards, found %', v_count;
  end if;

  -- After the other frames; the app lists each kind on its own.
  insert into public.rewards (position, id, kind, unlock_level, name_ar, name_en) values
    (10, 'frame_night', 'frame', null, 'إكليل أسود', 'Black wreath'),
    (20, 'frame_roses', 'frame', null, 'ورد الليل', 'Night roses');

  update public.achievements a
  set reward_id = n.reward_id
  from (values
    ('reactions_10', 'frame_night'),
    ('photos_5', 'frame_roses')
  ) as n (id, reward_id)
  where a.id = n.id and a.reward_id is null;

  get diagnostics v_count = row_count;
  if v_count <> 2 then
    raise exception 'expected reactions_10 and photos_5 without a reward in public.achievements, found %', v_count;
  end if;
end;
$$;
