-- New names for the titles that users wear next to their name.
--
-- Only the names change: ids, unlock levels and achievements stay, so whoever
-- unlocked or wears a title keeps it. All nine titles are listed, also the two
-- that keep their name, so this is the whole set the app has in its own texts
-- (titleCompany to titleWeeks). It fails, and changes nothing, when one of
-- them is missing.

do $$
declare
  v_count integer;
begin
  update public.rewards r
  set name_ar = n.name_ar, name_en = n.name_en
  from (values
    ('title_company', 'شرارة البداية', 'First Spark'),
    ('title_margins', 'ريشة الهوامش', 'Quill of the margins'),
    ('title_star', 'خطف الأضواء', 'Spotlight Stealer'),
    ('title_colours', 'عاصفة ألوان', 'Colour Storm'),
    ('title_gallery', 'حديث المعرض', 'Talk of the Gallery'),
    ('title_memories', 'صندوق الذكريات', 'Box of memories'),
    ('title_team', 'أسطورة المرسم', 'Studio Legend'),
    ('title_ink', 'سطوة الحبر', 'Reign of Ink'),
    ('title_weeks', 'موعد لا يفوت', 'Never Misses a Week')
  ) as n (id, name_ar, name_en)
  where r.id = n.id and r.kind = 'title';

  get diagnostics v_count = row_count;
  if v_count <> 9 then
    raise exception 'expected 9 titles in public.rewards, found %', v_count;
  end if;
end;
$$;
