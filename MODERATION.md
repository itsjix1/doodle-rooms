# Moderating the community

Everything here runs in the **SQL editor of the Supabase dashboard**. The app
has no moderation screen, and no user of the app can call these functions or
read the queue.

Replace `POST_ID`, `USER_ID` and `USERNAME` with real values and keep the
quotes. Every query below is run by the tests in `supabase/tests`.

| Status | Meaning |
| --- | --- |
| `published` | Everybody can see it. |
| `hidden` | 3 different users reported it. Nobody but its artists sees it until you decide. |
| `removed` | You took it down. You can restore it. |
| `withdrawn` | One of its artists took it back. This is final, for you too. |

## 1. See what is waiting

Posts that are hidden, and posts with reports you have not decided about.
Hidden ones come first.

```sql
select * from public.moderation_queue;
```

Only the hidden ones:

```sql
select * from public.moderation_queue where status = 'hidden';
```

Reasons: `inappropriate`, `hateful` (hateful or bullying), `personal_info`,
`spam`, `other`. A `withdrawn` post stays in the queue while its reports are
open, so that you can still decide about a ban. The last column is the title the
publisher gave the post, if any: a report can be about it.

## 2. Look at a post

Its title, how many strokes it has, and when it was published:

```sql
select
  p.id, p.title, p.kind, p.status, p.created_at, p.reaction_count,
  (
    select count(*)
    from public.board_strokes s
    where s.board_id = p.board_id
      and s.round_id is not distinct from p.round_id
      and s.drawing_id is not distinct from p.drawing_id
  ) as strokes
from public.posts p
where p.id = 'POST_ID';
```

Who is credited. `shows_name` is false for people who are shown as "another
artist": keep their names to yourself.

```sql
select
  f.id as user_id, f.username, f.display_name, c.shows_name,
  c.user_id = p.publisher_id as is_publisher,
  (
    select count(*)
    from public.board_strokes s
    where s.board_id = p.board_id
      and s.round_id is not distinct from p.round_id
      and s.drawing_id is not distinct from p.drawing_id
      and s.author_id = c.user_id
  ) as strokes
from public.posts p
join public.post_credits c on c.post_id = p.id
join public.profiles f on f.id = c.user_id
where p.id = 'POST_ID'
order by is_publisher desc, strokes desc;
```

The drawing itself, as an SVG picture. Copy the result into a file called
`post.svg` and open it in a browser. It is a little rougher than in the app.

```sql
select
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1080 1440" '
  || 'fill="none" stroke-linecap="round" stroke-linejoin="round">'
  || '<rect width="1080" height="1440" fill="#FFFFFF"/>'
  || string_agg(
    format(
      '<polyline points="%s" stroke="%s" stroke-width="%s" stroke-opacity="%s"/>',
      -- A dot is a line from a point to itself.
      case when jsonb_array_length(s.points) = 2
        then (s.points ->> 0) || ',' || (s.points ->> 1) || ' '
        else ''
      end
      || (select string_agg(v.value, ',' order by v.n)
          from jsonb_array_elements_text(s.points) with ordinality as v (value, n)),
      coalesce(s.color, '#FFFFFF'),
      s.width,
      case s.tool when 'marker' then '0.45' else '1' end
    ),
    '' order by s.seq
  )
  || '</svg>' as svg
from public.posts p
join public.board_strokes s
  on s.board_id = p.board_id
  and s.round_id is not distinct from p.round_id
  and s.drawing_id is not distinct from p.drawing_id
where p.id = 'POST_ID';
```

Its reports, newest first:

```sql
select r.reason, r.created_at, r.reviewed_at, f.username as reporter
from public.post_reports r
left join public.profiles f on f.id = r.reporter_id
where r.post_id = 'POST_ID'
order by r.created_at desc;
```

Reports of posts that are gone, because the members deleted the board or its
only member deleted their account. The drawing cannot be looked at any more,
and there is nothing left to decide:

```sql
select r.post_id, r.reason, r.created_at, r.reviewed_at, f.username as reporter
from public.post_reports r
left join public.profiles f on f.id = r.reporter_id
where not exists (select 1 from public.posts p where p.id = r.post_id)
order by r.created_at desc;
```

## 3. Decide

Nothing wrong with it: show it again and close its reports. After that it takes
3 new reports to hide it. On a post that is still visible this only closes the
reports.

```sql
select public.moderate_post('POST_ID', 'restore');
```

It breaks the rules: take it down and close its reports. It cannot be published
again.

```sql
select public.moderate_post('POST_ID', 'remove');
```

Both return the new status. A `withdrawn` post cannot be restored; `remove`
closes its reports.

Only the title breaks the rules: take it away, and the drawing stays. This
returns the title it had, or nothing when it had none. It is final: nobody can
give this post a title again, and `restore` does not bring it back.

```sql
select public.clear_post_title('POST_ID');
```

It does not close the reports or show a hidden post again. Run `restore`
afterwards for that. When you remove a post, its title goes with it.

## 4. Ban a user from publishing

A banned user cannot publish or report. They can still draw with friends, look
at the community and withdraw their posts. Their posts stay: remove them one by
one.

Find the user:

```sql
select id, username, display_name, publish_banned_until
from public.profiles
where username = 'USERNAME';
```

For 7 days:

```sql
select public.set_publish_ban('USER_ID', now() + interval '7 days');
```

For good:

```sql
select public.set_publish_ban('USER_ID', 'infinity');
```

Lift the ban:

```sql
select public.set_publish_ban('USER_ID', null);
```

Everyone who is banned now:

```sql
select id, username, publish_banned_until
from public.profiles
where publish_banned_until > now()
order by publish_banned_until;
```

All posts a user published, to look at them one by one:

```sql
select id, title, kind, status, created_at
from public.posts
where publisher_id = 'USER_ID'
order by created_at desc;
```

## 5. Reset an avatar

Avatars are one of the app's own pictures or a small drawing, never a photo. A
drawing can still break the rules. Find the user as in section 4, then look at
the drawing (`post.svg` as in section 2; no rows when the avatar is not drawn):

```sql
select
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1080 1080" '
  || 'fill="none" stroke-linecap="round" stroke-linejoin="round">'
  || format('<rect width="1080" height="1080" fill="%s"/>', p.avatar_color)
  || string_agg(
    format(
      '<polyline points="%s" stroke="%s" stroke-width="%s" stroke-opacity="%s"/>',
      -- A dot is a line from a point to itself.
      case when jsonb_array_length(s.value -> 'points') = 2
        then (s.value -> 'points' ->> 0) || ',' || (s.value -> 'points' ->> 1) || ' '
        else ''
      end
      || (select string_agg(v.value, ',' order by v.n)
          from jsonb_array_elements_text(s.value -> 'points')
            with ordinality as v (value, n)),
      coalesce(s.value ->> 'color', p.avatar_color),
      s.value ->> 'width',
      case s.value ->> 'tool' when 'marker' then '0.45' else '1' end
    ),
    '' order by s.n
  )
  || '</svg>' as svg
from public.profiles p
cross join jsonb_array_elements(p.avatar_strokes) with ordinality as s (value, n)
where p.id = 'USER_ID' and p.avatar_kind = 'drawn'
group by p.id;
```

Take it away. They are shown as a coloured circle with their initial again:

```sql
select public.reset_avatar('USER_ID');
```

This does not stop them from choosing or drawing a new one. The app shows the
change the next time it loads the profile.

## 6. The weekly event

Posts in the event are ordinary posts. They wait in the same queue, are hidden
after the same 3 reports, and leave the event when you remove them. Posts of the
event of this week, to look at them one by one:

```sql
select id, title, kind, status, created_at
from public.posts
where event_week = date_trunc('week', now() at time zone 'UTC')::date
order by created_at desc;
```

The event needs no weekly work: the themes take turns by `position` and start
over after the last one. A week starts on Monday at 00:00 UTC. The theme of this
week and of the next three:

```sql
select w.week, e.text_ar, e.text_en
from generate_series(0, 3) as n (weeks)
cross join lateral (
  select date_trunc('week', now() at time zone 'UTC')::date + 7 * n.weeks as week
) as w
cross join lateral public.event_of_week(w.week) as e
order by w.week;
```

Reword a theme. A week that already has posts keeps the text it started with:

```sql
update public.event_themes
set text_ar = 'هدية لصديق', text_en = 'A gift for a friend'
where position = 26;
```

Add a theme at the end. Another number of themes also changes which theme comes
in which week, the current one too unless it already has posts, so look at the
next weeks again afterwards:

```sql
insert into public.event_themes (position, text_ar, text_en)
select max(position) + 1, 'موضوع جديد', 'A new theme'
from public.event_themes;
```

## 7. Friends and blocks

Users block each other in the app, and there is nothing to approve. A block is
between two people and does not hide posts, so a drawing that breaks the rules
still needs a report. Never tell a user who blocked them: the app does not
either.

How many people blocked a user, when you decide about a ban. It proves nothing
by itself:

```sql
select count(*) as blocked_by
from public.user_blocks
where blocked_id = 'USER_ID';
```
