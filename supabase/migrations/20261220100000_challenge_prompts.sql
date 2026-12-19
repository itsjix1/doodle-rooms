-- Drawing ideas for challenge boards.
--
-- The app never has a copy of this list, so new ideas only need SQL:
--
--   insert into public.challenge_prompts (mood, text_ar, text_en)
--   values ('cozy', '...', '...');
--
-- To retire an idea, set active = false. Rounds keep a copy of the text they
-- were played with, so changing or deleting an idea never changes the past.

create table public.challenge_prompts (
  id bigint generated always as identity primary key,
  mood text not null,
  text_ar text not null,
  text_en text not null,
  active boolean not null default true,

  constraint challenge_prompts_mood_check
    check (mood in ('eerie', 'cozy', 'nostalgic', 'twist')),
  constraint challenge_prompts_text_ar_check
    check (text_ar = btrim(text_ar) and char_length(text_ar) between 1 and 120),
  constraint challenge_prompts_text_en_check
    check (text_en = btrim(text_en) and char_length(text_en) between 1 and 120),
  constraint challenge_prompts_text_ar_key unique (text_ar),
  constraint challenge_prompts_text_en_key unique (text_en)
);

comment on table public.challenge_prompts is
  'Ideas for challenge rounds. Readable by everyone, changed with SQL only.';

alter table public.challenge_prompts enable row level security;

revoke all on table public.challenge_prompts from anon, authenticated;
grant select on table public.challenge_prompts to anon, authenticated;

create policy "Everyone can read the challenge prompts"
  on public.challenge_prompts
  for select
  to anon, authenticated
  using (true);

insert into public.challenge_prompts (mood, text_ar, text_en) values
  ('eerie', 'قطة بقبعة مهرّج تمسك بالوناً أحمر', 'A cat in a clown hat holding a red balloon'),
  ('eerie', 'ضفدع فيلسوف جالس فوق جمجمة صغيرة', 'A philosopher frog sitting on a small skull'),
  ('eerie', 'دمية خزفية بعينين واسعتين في غرفة معتمة', 'A wide-eyed porcelain doll in a dim room'),
  ('eerie', 'شبح بقبعة صوف يحمل كوب قهوة دافئاً', 'A ghost in a wool hat holding a warm cup of coffee'),
  ('eerie', 'عنكبوت صغير ينسج شبكة من اللؤلؤ على مرآة قديمة', 'A tiny spider weaving a pearl web on an old mirror'),
  ('eerie', 'وحش خجول يختبئ تحت السرير ومعه مصباح', 'A shy monster hiding under the bed with a flashlight'),
  ('eerie', 'خفاش نائم مقلوباً يحتضن دميته', 'A bat sleeping upside down, hugging its doll'),
  ('eerie', 'كعكة عيد ميلاد لها أسنان', 'A birthday cake with teeth'),
  ('cozy', 'فطرة تختلس النظر من خلف جذع شجرة', 'A mushroom peeking out from behind a tree trunk'),
  ('cozy', 'زهرة زنبق بألوان الغروب', 'A lily in sunset colors'),
  ('cozy', 'رسالة مربوطة بخيط تحت قطرات المطر', 'A letter tied with string under raindrops'),
  ('cozy', 'فانوس زجاجي معلّق على غصن في ضباب الصباح', 'A glass lantern hanging from a branch in morning fog'),
  ('cozy', 'عش فيه بيضة مرسوم عليها نجوم', 'A nest with an egg painted with stars'),
  ('cozy', 'ثعلب نائم ملتفّ حول كوب شاي', 'A fox asleep, curled around a cup of tea'),
  ('cozy', 'بيت صغير داخل جذع شجرة ونافذته مضاءة', 'A tiny house inside a tree trunk with a lit window'),
  ('cozy', 'قنفذ يحمل مظلة من ورقة شجر', 'A hedgehog holding a leaf umbrella'),
  ('nostalgic', 'نبتة في أصيص تراقب المطر من النافذة', 'A potted plant watching the rain from the window'),
  ('nostalgic', 'مسافر بقبعة صوف على تلة وقت الغروب', 'A traveler in a wool hat on a hill at sunset'),
  ('nostalgic', 'دراجة قديمة بجانب جدار عليه طحالب', 'An old bicycle by a mossy wall'),
  ('nostalgic', 'مصباح مكتب مضاء فوق دفتر مفتوح في منتصف الليل', 'A desk lamp glowing over an open notebook at midnight'),
  ('nostalgic', 'سماعات متشابكة على حافة سرير', 'Tangled earphones on the edge of a bed'),
  ('nostalgic', 'شريط كاسيت ونبتة صغيرة على رف', 'A cassette tape and a small plant on a shelf'),
  ('nostalgic', 'محطة حافلات فارغة تحت المطر ليلاً', 'An empty bus stop in the rain at night'),
  ('nostalgic', 'قطة نائمة فوق لوحة مفاتيح دافئة', 'A cat asleep on a warm keyboard'),
  ('twist', 'شيء ناعم فوق شيء قاسٍ', 'Something soft on top of something hard'),
  ('twist', 'العالم من عين حشرة تحت عشب طويل', 'The world through a bug''s eyes under tall grass'),
  ('twist', 'لونان فقط مع لمسة حمراء واحدة', 'Only two colors and one touch of red'),
  ('twist', 'وجه بلا ملامح، الشعر والضوء فقط', 'A face with no features: only hair and light'),
  ('twist', 'ارسم بخط واحد دون أن ترفع إصبعك', 'Draw it in one line without lifting your finger'),
  ('twist', 'حيوان نصفه نبات', 'An animal that is half plant'),
  ('twist', 'أكبر شيء في العالم داخل أصغر صندوق', 'The biggest thing in the world inside the smallest box'),
  ('twist', 'ارسم صوتاً تحبه', 'Draw a sound you love');

notify pgrst, 'reload schema';
