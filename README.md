<p align="center">
  <img src="docs/assets/apple-touch-icon.png" width="120" alt="Doodle Rooms app icon">
</p>

<h1 align="center">Doodle Rooms · غرف الرسم</h1>

<p align="center">
  Draw with friends on one shared board, live, with voice chat. Arabic first, built with Flutter and Supabase.
</p>

<p align="center">
  <a href="https://github.com/itsjix1/doodle-rooms/releases/latest">Download for Android</a> ·
  <a href="https://itsjix1.github.io/doodle-rooms/en/">Website</a> ·
  <a href="https://itsjix1.github.io/doodle-rooms/en/privacy.html">Privacy policy</a>
</p>

## Screenshots

The app in Arabic, its default language. It is also available in English.

<table>
  <tr>
    <td align="center" valign="top" width="260">
      <img src="screenshots/free-room.png" width="240" alt="Free room with three members drawing a night camp together, voice on"><br>
      <b>Free room</b><br>
      <sub>Draw live together, with voice</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/shapes.png" width="240" alt="Shapes panel open under a little town drawn with shapes"><br>
      <b>Shapes</b><br>
      <sub>Lines, arrows, hexagons and more</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/home.png" width="240" alt="Home screen with a greeting, the idea of the day, and buttons to create or join a board"><br>
      <b>Home</b><br>
      <sub>The idea of the day, and new boards</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="260">
      <img src="screenshots/scrapbook.png" width="240" alt="Scrapbook of a picnic with four pictures, notes and doodles"><br>
      <b>Scrapbook</b><br>
      <sub>Photos and notes above the drawing</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/challenge-ideas.png" width="240" alt="Challenge screen with three ideas to vote for"><br>
      <b>Challenge</b><br>
      <sub>Vote for the idea to draw</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/versus-reveal.png" width="240" alt="Reveal of a versus round: four drawings of the same idea, with badges"><br>
      <b>The reveal</b><br>
      <sub>Side by side, with badges</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="260">
      <img src="screenshots/community-feed.png" width="240" alt="Community screen with published drawings and their titles"><br>
      <b>Community</b><br>
      <sub>Drawings people published</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/profile.png" width="240" alt="Profile with a drawn avatar in a frame, a title, the level and achievements"><br>
      <b>Profile</b><br>
      <sub>Avatar, title, level and achievements</sub>
    </td>
    <td align="center" valign="top" width="260">
      <img src="screenshots/friends.png" width="240" alt="Friends screen with two board invites and three friends"><br>
      <b>Friends</b><br>
      <sub>Find friends and invite them</sub>
    </td>
  </tr>
</table>

## Features

- **Live drawing** for two to four people on one board: strokes appear while they are being drawn, with everyone's pen position and presence.
- **Pen, marker and eraser** with a colour picker, undo and redo, pan and zoom up to 5x.
- **Shapes**: straight lines, arrows, rectangles, circles, speech bubbles and more, dragged with the pen or the marker.
- **Eyedropper**: touch the drawing to pick a colour that is there, with a magnifier above the finger.
- **Private rooms** joined with an 8-character code (older 6-character codes still work), and **voice chat** inside them.
- **Scrapbook boards**: photos from the gallery or camera and text notes above the drawing. Everyone can move, scale and rotate them live, and a finished scrapbook can be shared as an image. Always private.
- **Challenge boards**: one drawing idea against the clock, in rounds of 5, 10 or 15 minutes. As a team on one canvas, or versus: everyone draws alone, then the drawings are revealed side by side and members give each other badges. No ranking.
- **Community gallery**: publish finished drawings for everyone to see and react to. Names are hidden unless each artist shows their own, and any of them can withdraw the drawing at any time. No comments.
- **Weekly event**: one theme a week that everyone can draw and publish to. No winners, no rankings.
- **Idea of the day**: the same drawing idea for everyone, to draw alone or with others. No streaks and no reminders.
- **Friends**: found by name or username, or added from a shared board, and invited to private boards. Who can be found by name is up to each user, and off until they agree. With silent blocking, and without online status, messages or contact access.
- **Public boards** found through quick match.
- **Finish by vote**: a board is finished when more than half of its members agree, and stays in their profiles.
- **Drafts**: unsaved strokes survive closing the app or losing the connection.
- **Guest mode** with a practice canvas, no account needed.
- **Accounts** with email and a 6-digit code, or native Google sign-in. Names, email and password can be changed, and accounts deleted, in the app.
- **Avatars**: one of 24 pictures, or one drawn in the app. No photo uploads.
- **Levels, achievements and rewards**: finishing boards together, challenge rounds and published drawings give XP. They unlock avatar frames, titles and pen brushes, which only change how things look. Friends and members of a shared board can see each other's level. No rankings, no streaks.
- **Arabic and English**, with full right-to-left layout.

## Download

Android 7.0 or newer. These links always give the newest release:

| File | For |
| --- | --- |
| [`doodle-rooms-arm64.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-arm64.apk) | Recommended: almost every phone since 2017 |
| [`doodle-rooms-armv7.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-armv7.apk) | Older 32-bit phones |
| [`doodle-rooms-universal.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-universal.apk) | Any device, but a much larger download |

All of them are signed with the same key and can replace each other without losing anything.

## Tech stack

| Area | Tools |
| --- | --- |
| App | Flutter, Dart, Riverpod, go_router |
| Backend | Supabase: Postgres, Auth, Realtime, Edge Functions (Deno) |
| Voice | LiveKit (WebRTC) |
| Drawing | `CustomPainter`, `perfect_freehand` |
| Avatar frames | SVG, compiled by the build (`vector_graphics`) |
| Localization | gen-l10n with ARB files (Arabic, English) |

## Architecture

### App

The code is organised by feature. Each feature has up to four layers, and the presentation layer never sees backend errors or types:

```
lib/
  core/            Config, router, theme, localization, shared widgets
  features/
    auth/          Sign-up, email codes, Google sign-in, account completion
    account/       Editing the names, email, password and language
    avatar/        Preset pictures drawn in code, and the avatar canvas
    boards/        Create, join, quick match, members, finish votes, deletion
    canvas/        Drawing engine: model, gestures, rendering, saving, drafts
    live/          Realtime protocol, presence, remote strokes and pens
    scrapbook/     Photos and notes: editing, upload, cache, live sync, export
    challenge/     Rounds: ideas and votes, the shared clock, reveal, badges
    voice/         LiveKit room, microphone permission, voice controls
    community/     Gallery: feeds, weekly event, publishing, reactions, reports, the inbox
    ideas/         The idea of the day
    friends/       Friends, search, requests, blocks, board invites
    progress/      Levels, achievements, frames and titles, the toasts
    home/ profile/
  l10n/            ARB files and generated localizations
```

- `domain`: plain models and rules, such as validation, the stroke model and the live protocol.
- `data`: repositories behind interfaces, which turn backend errors into typed failures.
- `application`: Riverpod providers and controllers.
- `presentation`: screens and widgets.

go_router has one redirect function that depends only on the auth state. It sends guests to sign-in with a return path, and first-time Google users to account completion.

### Backend

- Every table has row level security. Clients can read the rows of boards they belong to and cannot write to board tables directly.
- All board changes go through `security definer` functions (`create_board`, `join_board_by_code`, `quick_match`, `save_strokes`, `vote_finish` and others). They check membership, lock the board row where seats or votes are counted, and raise stable error codes that the app maps to localized messages.
- Triggers keep the rules true whatever the cause: a board always has an admin, and votes are counted again when a member leaves.

### Strokes

A drawing is an append-only log of vector strokes, not an image. Points are stored in logical units on a 1080 x 1440 canvas, so a board looks the same on every screen. The client generates the stroke IDs. Saved strokes never change, so loading is a paged read by `seq`, the order in which the server saved them.

What is painted over what is another order, `paint_order`, so that saving never changes how a drawing looks. A stroke gets it when it is finished: one more than the highest its author's device knows on that canvas (a Lamport clock), so it is above everything they could see. It goes along in live messages, drafts and saving, and every device, the results of a round and published posts paint by `(paint_order, id)`. The pieces of a line that is too long for one stroke share it, and their IDs follow each other. The server keeps it within a million of the highest one on the canvas, and gives strokes from apps that do not send one (before 1.4.0) the next one. Those apps still paint by `seq`.

A pen stroke can have a `brush`, such as a pencil or an airbrush. It is an extra key next to `tool: "pen"`, so versions that do not know it draw a plain pen line. The server refuses a brush its author has not unlocked.

A shape is a stroke of the pen or the marker with its corners as points and `shape: true`, which says that it is painted from point to point instead of being smoothed like a line drawn by hand. It never has a brush, and is never simplified or split. Which shape it was is not kept. Versions that do not know the key paint a line through the same points. While a shape is being dragged only its author sees it; when the finger lifts it is sent whole.

### Realtime protocol

Each board has one private Supabase Realtime channel. Policies on `realtime.messages` let only its members join and send.

1. While someone draws, the app sends `stroke_begin`, the new points in `stroke_points`, and `stroke_end` with the finished stroke exactly as it will be saved. Receivers show the points bit by bit until the next ones arrive.
2. `strokes_saved`, `strokes_add` and `stroke_remove` keep unsaved strokes in step through saving, redo and undo.
3. On every join, the app sends `sync_request` to get the others' unsaved strokes, and fetches committed strokes after the last `seq` it has. This repairs gaps after a lost connection.
4. `item_upsert`, `item_remove`, `item_lock` and `item_unlock` carry the photos and notes of scrapbook boards (see below).
5. `round_changed`, `candidate_added`, `vote_changed`, `ready_changed`, `extension_vote` and `badge_given` say that a round of a challenge board changed, and `drawing_presence` that someone is drawing (see below).
6. `member_removed` tells the room that someone was removed or left. It is only a hint: the app it names asks the server before it closes the room.

**Any message may be lost.** Each `stroke_points` repeats the points of the one before. Finished strokes come with their paint order, so one that is late still gets to its place, and with the ids of the sender's latest unsaved ones, which are also repeated a few times after the last change. An app that misses one asks for it with `strokes_request`, a limited number of times. A stamp that grows with every message decides whether an undo or a late stroke is the newer.

**Messages are rationed.** Realtime allows 100 messages a second for the whole project on the free plan, and counts every delivery. Each app works out its share of 48 a second for its room from who is connected and who is drawing: ten messages a second when two are there, three when four draw at once. What has to wait is replaced by newer news instead of queuing up. After a lost connection, sending starts slowly.

**Apps before 1.4.0** ignore the new event and fields. While one is in the room, finished strokes are sent as `strokes_add`, which it understands.

Messages carry a protocol version. Anything malformed, over the size limits or from a non-member is ignored.

### Scrapbook items

Photos and notes are rows in `board_items`, not strokes, because they change after they are added. Each has a place, scale, rotation, a layer (`z`) and a `version`.

- **Writes** go through `upsert_board_item`, `reorder_board_item` and `delete_board_item`. They check membership, that the board is live, and the limits: 100 items, 20 of them photos, and 200 characters per note. Any member can move an item, only its author can edit its content, and its author or an admin can delete it.
- **Conflicts:** the last write wins by `version`. Every device applies the same rule, so all of them end with the same board.
- **Dragging** sends at most 10 `item_upsert` messages a second, within the ration of the room, and saves once, at the end. `item_lock` stops others from grabbing the same item, and expires by itself if its owner disappears.
- **Gaps** are repaired like strokes: after every join, the app loads the items again with `get_board_items` and merges them with its own unsaved changes.

### Avatars

A user has a picture (`avatar_kind`: `none`, `preset` or `drawn`) on top of the colour of their profile. There are no photo uploads.

- **Presets** are 24 designs painted in code. The database only stores the id, and accepts the ids of `avatar_preset_ids()`.
- **Drawn avatars** are strokes on a 1080 x 1080 canvas, made with the drawing engine of the boards. They are simplified before saving, and `set_avatar` checks their shape and limits: 200 strokes, 2000 points and 24 KiB.
- **Fallback:** without an avatar, or with one that the app does not know, the coloured circle with the initial is shown.
- **Community:** the avatar of an artist is sent and shown only together with their name. A response has each avatar once, in an `avatars` map keyed by a SHA-256 of its content, and the credits refer to the key. The app keeps avatars by it. Without `p_avatars` the functions answer with plain lists, as apps before 1.4.0 expect.

### Levels and rewards

- **Ledger:** `xp_events` has one row per event, unique by user, kind and source, so a retry or the backfill cannot count twice. Triggers add the rows where the events happen. Clients cannot read or write the table.
- **Tuning:** `xp_rules()` has the XP and the daily cap of each kind, and `xp_for_level()` the curve. The level is always computed and never stored.
- **Catalog:** `achievements` and `rewards` hold the texts and conditions. The app draws the frames and brushes by their id, and shows nothing for one it does not know.
- **Frames** are the SVG files in `assets/frames`, one for each id. The build compiles them to the `vector_graphics` format, so the app never parses SVG, and it reads each one once. A frame lies over the avatar at 1.45 times its size. Avatars smaller than 32 have none.
- **Who sees what:** `my_progress()` is about the caller. `get_profile_showcase()` answers for friends and members of a shared board only. In the community, the frame and title travel with the avatar, so they are sent only with a name.

### Deleting boards

- **Remove from my list** (`hide_board`, `unhide_board`) sets `hidden_at` on the user's own membership of a board that is over. Other members cannot read it.
- **Delete for everyone** needs a yes from every current member (`request_board_deletion`, `vote_board_deletion`). The first no cancels the request, and so does someone who joins. It expires after 7 days, and whoever asked waits 24 hours before asking again. When a member leaves, the answers of the others decide. Someone alone deletes the board without a vote.
- **What goes:** the row in `boards`, and with it by foreign key everything else, community posts included. The files are listed in `board_item_deletions` for the media cleanup. `deleted_boards` keeps the id, so that the app can say why the board is gone, and `post_reports` keep the id of their post.
- **Live:** `vote_changed` tells the room to read the vote again. An open room also asks every 30 seconds, because a finished board that was opened later has no channel.

### Challenge rounds

A challenge board plays up to 20 rounds. The state of a round lives in Postgres and changes only through functions, which lock the board row first:

```
              all members ready,           the time is over
              or an admin starts           (any member may ask)
  ┌─────────┐   2+ members     ┌─────────┐                    ┌────────┐
  │ picking │ ───────────────▶ │ drawing │ ─────────────────▶ │ reveal │
  └─────────┘                  └─────────┘                    └────────┘
       ▲                         │     ▲                           │
       │                         └─────┘                           │
       │              team: +5 minutes, once, by majority          │
       │                                                           ▼
       └──────────────── an admin opens the next round ───────── done
```

- **Picking:** a round starts with a random card from `challenge_prompts`, and members can add up to three more ideas: other cards, or their own words on private boards. Everyone has one vote. Most votes win, and the idea that was added first wins a tie.
- **The clock:** `ends_at` is set by the server. Every answer carries the server's time, from which the app works out how far its own clock is off, so all members see the same countdown.
- **The end of a round** needs no scheduled job. When `ends_at` has passed, every app asks for the reveal after a short random delay. The first request changes the phase and the others change nothing. Strokes are accepted for 3 more seconds, so the last ones drawn in time also arrive in time.
- **Live messages** carry only the number and the `revision` of the round, never its content. An app that is behind reads the state again with `get_challenge_state`, as it does after every join, so a lost or forged message cannot show a wrong state.

**Versus rounds are private until the reveal**, and that does not depend on the app:

- Every stroke of a round has a `round_id`, and in versus rounds a `drawing_id`. The select policy on `board_strokes` gives a versus stroke only to its author until the phase is `reveal`.
- `get_round_strokes` applies the same rule, because `security definer` functions are not subject to policies. `get_board_strokes` never returns strokes of a round.
- The app sends no stroke or pen messages in a versus round. The others only get `drawing_presence`.

Tests read the table and call the functions as another member, before and after the reveal.

### Photos

```
Gallery / camera ──▶ on the phone: turn upright, at most 1600 px, JPEG, no metadata
                       │ upload with progress and retry
                       ▼
              private bucket "board-media": <board_id>/<item_id>.jpg
                       │ only then: upsert_board_item and item_upsert
                       ▼
Other members ◀── short-lived signed URL, then the cache on the device

Deleted item, board or account ──▶ hourly job ──▶ media-cleanup ──▶ Storage API
```

- **Processing** decodes the photo and encodes only its pixels again, so EXIF data such as the GPS position cannot survive. A test proves it with a geotagged photo.
- **The bucket** is private and accepts only JPEG and WebP files up to 2 MB. Policies on `storage.objects` let the members of a board read its files, and upload only into the folder of a live scrapbook board that has room for more photos. Nobody can replace a file.
- **Cleanup:** Supabase Storage files [cannot be deleted with SQL](https://supabase.com/docs/guides/storage/management/delete-objects). `pg_cron` and `pg_net` call the `media-cleanup` Edge Function every hour. It asks the database which files no item uses and deletes them through the Storage API. The shared secret is kept in Supabase Vault and in the function's secrets.

### Community

Members can publish a finished free board, the drawing of a team round, or their own drawing of a versus round to a gallery that everyone can browse, also without an account. Scrapbooks can never be published, and the database enforces it.

```
publish_work(board, round, drawing) ──▶ posts: which work, who published it, status
                                        post_credits: who took part, name shown or not
                                        post_notices: tells the other members
Viewer: get_community_feed() ──▶ 10 posts a page ──▶ get_post_strokes(post)
                                                      │ strokes of that work only
                                                      ▼
                                   painted on the phone, thumbnail kept in its cache
```

**A post is a reference, not an upload.** It names a board, a round and a drawing, and the strokes stay where they are:

- There is no image to store, resize or delete, and nothing to upload. A client can only point at strokes that were drawn in the app, so nobody can publish a photo or any other file.
- A withdrawn post is gone at once. There is no public file URL that outlives it.
- The drawing stays sharp at any zoom, because the viewer's phone paints it with the same renderer as the canvas. Thumbnails are painted two at a time and cached on the device.
- `get_post_strokes()` is the only way for outsiders to read strokes. It returns the strokes of one published work and nothing else about the board: no title, code, members, stroke authors or ideas that members wrote.
- **Titles:** a post has the title its publisher typed (`p_title` of `publish_work()`), or none. The app fills in the board's title as a suggestion; the server never does. The publisher can add one once to a post without a title (`add_post_title()`), and nobody can change it. A moderator can take it away for good.

**Consent** is per person:

- Any member can publish shared work without waiting for the others. A versus drawing can be published only by its author.
- Everyone who took part is credited as "Another artist" until they choose to show their own display name. Functions take the user from the JWT, so nobody can choose for someone else, and the answers never say who an anonymous artist is.
- The other members get a notice in the app, with both choices right there: show my name, or withdraw.
- Any credited member can withdraw a work at any time. It is permanent, so the app asks once before it. The row stays with the status `withdrawn`, and a unique index on the work makes sure that nobody can publish it again.

**Reactions** are four fixed ones. The titles of posts are the only free text in the community: there are no comments, captions or report messages to moderate.

**Moderation:**

- A user can report a post once, for one of five reasons, and at most 20 posts a day. Reporting also hides the post for that user.
- Three different reporters hide a post automatically (`hidden`) until a moderator decides. Its artists still see it and its state.
- A moderator works in the SQL editor with the `moderation_queue` view, `moderate_post()` and `set_publish_ban()`. No client role can use them. [MODERATION.md](MODERATION.md) has the queries to copy, and the tests run every one of them.
- Publishing is limited to 6 works a day per user, withdrawn ones included.

Feeds are paged by key instead of by offset (`created_at, id`, and the number of reactions first for the top of the week), so new posts do not shift the pages. The [community rules](https://itsjix1.github.io/doodle-rooms/en/community-rules.html) are linked where people publish and report.

### Idea of the day and weekly event

Neither needs a scheduled job, and both use UTC, so everyone sees the same one.

- **The idea** is drawn from `challenge_prompts` by the first request of the day and kept in `daily_ideas`. No idea comes again until all of them had their day. `create_idea_board()` makes a normal free board and links the idea in `board_ideas`. It also takes the idea of yesterday, for a screen that was open at midnight.
- **The theme** follows from the date: the 26 rows of `event_themes` take turns. `weekly_events` keeps the text of a week from its first post on, so a later change of the themes does not rewrite past events.
- **Taking part:** `publish_work()` has an optional `p_event_week`, and accepts only the current week. The post is an ordinary one, with the same limits, reports and moderation. The first one in a week gives its publisher 30 XP.
- **Guests** can read the current event and its posts, as they can the rest of the community. Past events need an account.

### Friends and blocks

- **Search:** `search_users()` finds people who agreed to it (`profiles.discoverable`, null until they were asked), friends, and people with an open request to the caller. Anyone else comes up only for their exact username, and then only that username comes back. Case, tashkeel, tatweel and the variants of alef, taa marbuta and alef maqsura do not matter. Similar spellings are found with `pg_trgm` and, for short names, the edit distance of `fuzzystrmatch`. Typing sends nothing to anybody.
- **No access to the tables:** `friendships`, `friend_requests`, `user_blocks` and `board_invites` have no client privileges at all. Everything goes through functions that take the user from the JWT.
- **Silent by design:** declining leaves the request open for its sender, and asking again within 30 days looks sent but does not arrive. A blocked person gets `user_unavailable`, the same answer as for a username that does not exist, and the search leaves both of them out for each other. A declined request looks like one that is open there, too.
- **Limits:** 60 searches a minute and 600 a day, of which only the times are kept, 20 requests a day, 30 usernames an hour that were not found, and 200 friends. They are counted under a lock, also when many requests arrive at once.
- **Invites** are for live private boards and end after 7 days, with the board or with the friendship. `accept_board_invite()` joins through the same function as the code, so seats and state are checked once for both. Someone an admin removed can be invited back only by an admin.
- **Quick match** skips boards with a member who blocked the user, or whom the user blocked.
- **The badge** is a count that the app reads when it opens or comes back to the front (`friend_counts()`). There are no push notifications.

### Voice

```
App ──(Supabase JWT, board ID)──▶ voice-token Edge Function
                                    │ verifies the JWT
                                    │ calls voice_access() as the user
                                    ▼
App ◀──(LiveKit URL and token)── signs a token for that board's room
App ──(WebRTC audio)──▶ LiveKit
```

`voice_access()` requires membership of a private board that is live or was finished by its members less than an hour ago, and limits each user to 20 tokens a minute. A token is valid for one hour, for one room, and for microphone audio only.

When an admin removes a member, the admin's app calls the same function with `action: "kick"`. `voice_kick_access()` checks that the caller is an admin of that board and that the target is no longer a member, and the function then disconnects them with LiveKit's `RemoveParticipant`.

The live channel, presence and voice belong to the room, not to what it shows. They stay on through every phase of a challenge, and also after the members finish the board, until each of them leaves the room. They end when a member is removed or the board expires. A finished board that is opened later has none of them.

## Key engineering decisions

- **Vectors instead of pixels.** Strokes stay small to send and sharp at any zoom. Ramer–Douglas–Peucker simplification removes points that would not be visible.
- **IDs made on the client.** Retrying a save after a lost response cannot duplicate strokes, and duplicates from any realtime path are ignored by ID.
- **Two-layer rendering.** Finished strokes are cached as an image and only the active ones are painted each frame. When zoomed in, the visible part is rendered again at full resolution. New strokes are added to the image, and a drawing with many textured strokes is painted over several frames, so the screen never waits for it.
- **One function paints every stroke.** The canvas, previews, published drawings and exports all use `paintStroke`. The texture of the pencil and the airbrush comes from a random generator seeded with the first point of the stroke, so it is the same on every device and nothing about it is saved.
- **The eyedropper looks at a picture, not at the strokes.** When it is switched on, the canvas as it is on the screen is read back once, and again at most four times a second when something on it changes. Moving the finger only looks up pixels of that picture, so a full board is as quick as an empty one.
- **The database is the authority.** Seat limits, votes, roles and rate limits are enforced in Postgres, so a modified client cannot get around them.
- **Published works are references to strokes.** The gallery needs no image storage, and withdrawing a drawing really removes it.
- **Photos are uploaded before they are announced.** Nobody sees an item whose file is missing, and an upload that never becomes an item is cleaned up.
- **Board codes are treated like passwords.** They have 8 characters (more than 850 billion combinations) and come from a cryptographic random source with rejection sampling, without characters that look alike.
- **Broadcast for live, Postgres for truth.** Live messages may be lost, and what is missing is asked for again. Committed strokes are always recovered from the database.
- **Shared boards outlive accounts.** Deleting an account hands its shared boards to another member and keeps the strokes and notes without an author. Photos are deleted, and works this user published are withdrawn.

## Security

- No secrets in the app or this repository. The app only contains the Supabase URL, the publishable key and the Google web client ID. LiveKit credentials exist only as Edge Function secrets.
- Functions that are not meant for clients have their `execute` privilege revoked, and every `security definer` function has an empty `search_path`.
- Guessing board codes is slow: after 10 failed joins in 10 minutes, a user cannot join by code until the window passes. The database counts them, also when many requests arrive at once.
- Birth dates are used only for the 13+ check. No function or policy returns them to other users.
- Photos are in a private bucket, and only members of the board can create a signed URL for them. A signed URL works for anyone who has it until it expires, so it is short-lived.
- A board that does not exist and a board you are not a member of give the same error.
- Google sign-in uses a hashed nonce, so a captured ID token cannot be reused.

### When a member is removed

The database refuses a removed member at once: they cannot read the board, save strokes or get a voice token. Connections that are already open are closed like this:

- **Live channel:** Realtime checks its policies when a client joins a channel and when the client sends a new JWT, [not for every message](https://supabase.com/docs/guides/realtime/authorization#updating-rls-policies), and it has no way to disconnect one user. So the removed member's app leaves by itself: it asks the server whether it is still a member when a `member_removed` message names it, when the channel reconnects or is refused, and when the app returns from the background.
- **Voice:** the server disconnects them from LiveKit. LiveKit Cloud also [refuses the tokens they still have](https://docs.livekit.io/intro/basics/rooms-participants-tracks/participants/#remove-participant).

What this does not cover:

- **A modified app** can ignore the message and stay on the live channel until its JWT expires (one hour by default in Supabase). Until then it can follow the live drawing and who is present, and send live messages, even under another member's name. It cannot save anything to the board. A shorter JWT expiry in the Supabase Auth settings shortens this time.
- **The voice kick is sent by the admin's app**, which tries four times. If it goes offline right after removing someone, only the removed member's own app ends their voice session.
- **A self-hosted LiveKit server** does not revoke tokens, so a modified app could rejoin voice until its token expires, after at most one hour.
- **There are no bans from a board.** A removed member who still has the board code can join again. Only invites know about the removal: such a member can be invited back by an admin only.
- **Whether a username exists** is not a secret: sign-up has to tell people that a name is taken. The limit on username searches covers friend requests only.

Please report security problems to [jixcontact1@gmail.com](mailto:jixcontact1@gmail.com) instead of opening a public issue.

## Testing

| Suite | Tests | Covers |
| --- | ---: | --- |
| Flutter | 1204 | Domain rules, repositories, the brushes and how they are painted, avatars, levels and rewards, account editing, photo processing, live, scrapbook, challenge and voice sessions, the same painting order on every device, publishing, reactions and reports, the idea of the day, weekly events, friends, the search for people and invites (with randomized games of several members on bad connections), and whole-app widget flows with fake backends |
| Migrations ([PGlite](https://pglite.dev)) | 499 | Applies the real migrations to an in-process Postgres with stubbed `auth` and `storage` schemas, and tests board codes, scrapbook items and limits, every phase of a challenge round, the privacy of versus drawings, badges, what can be published and by whom, anonymity, withdrawals, feeds, reports and moderation, avatars, username changes, the storage policies, media cleanup, account deletion, hiding boards, the vote to delete a board and what goes with it, the join limit, XP and its daily caps, achievements, rewards and brushes, the names and pictures of the frames, the idea of the day and its order, week boundaries, event XP, every rule and limit of friends, blocks and invites, who the search finds and what it shows of them, the titles of posts, the painting order of strokes and its limits, the answers that apps before 1.4.0 expect, who gets voice, and the voice kick checks |
| Edge Functions (Deno) | 30 | `voice-token`: request checks, error mapping, the permissions inside the token, and removing people from voice. `media-cleanup`: the secret, batches and failures |

```bash
flutter analyze
flutter test

cd supabase/tests && npm ci && npm test

cd supabase/functions/voice-token && deno task test
cd supabase/functions/media-cleanup && deno task test
```

## Local setup

You need the Flutter SDK (stable), the Android SDK, a Supabase project, and a LiveKit project for voice.

### 1. App configuration

Copy `env.example.json` to `env.json` (ignored by git) and fill it in:

| Key | Value |
| --- | --- |
| `SUPABASE_URL` | Project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Publishable key (never a secret key) |
| `GOOGLE_WEB_CLIENT_ID` | Client ID of the Google Cloud "Web application" OAuth client |

### 2. Database

Run the files in `supabase/migrations` in file name order, in the SQL editor or with `supabase db push`:

1. `create_profiles`
2. `google_account_completion`
3. `create_boards`
4. `schedule_board_expiry` (needs the `pg_cron` extension)
5. `create_board_strokes`
6. `board_realtime_authorization`
7. `board_finish_votes`
8. `voice_access`
9. `delete_my_account`
10. `join_attempt_limit`
11. `voice_kick_access`
12. `eight_character_codes`
13. `board_items`
14. `board_media_storage` (creates the `board-media` bucket)
15. `delete_account_media`
16. `schedule_media_cleanup` (after step 5 below; needs `pg_cron` and `pg_net`)
17. `challenge_prompts` (the drawing ideas; add more with SQL)
18. `challenge_rounds`
19. `challenge_strokes`
20. `challenge_badges`
21. `community_posts`
22. `community_reactions_reports`
23. `community_moderation`
24. `delete_account_posts`
25. `voice_after_finish`
26. `avatars` (needs step 25)
27. `account_editing`
28. `board_deletion`
29. `hide_boards` (needs step 28)
30. `community_avatar_map`
31. `xp_ledger` (also counts past activity)
32. `achievements_rewards`
33. `brushes`
34. `show_frames_titles`
35. `daily_idea`
36. `weekly_events` (seeds the 26 themes)
37. `friends`
38. `board_invites`
39. `rename_titles`
40. `friend_search` (adds the extensions `pg_trgm` and `fuzzystrmatch` in the schema `extensions`)
41. `post_titles`
42. `avatar_frames`
43. `new_brushes`
44. `paint_order`
45. `shape_strokes`

### 3. Authentication

- **Email:** turn on email confirmation and use the templates in `supabase/email_templates`. They send the 6-digit code; `change_email.html` is the "Change email address" template.
- **Changing email and password:** keep "Secure email change" on, so that both addresses have to confirm, and turn on "Require current password when updating", so that the server checks it too.
- **Google:** enable the provider with the web client ID and keep "Skip nonce checks" off. In Google Cloud, add an Android OAuth client for `com.jix.doodle_rooms` with the SHA-1 of each signing key you use (debug and release).

### 4. Voice

```bash
supabase link --project-ref <project-ref>
supabase secrets set LIVEKIT_URL=<url> LIVEKIT_API_KEY=<key> LIVEKIT_API_SECRET=<secret>
supabase functions deploy voice-token --no-verify-jwt
```

The function verifies the JWT itself, which is why the gateway check is off.

### 5. Media cleanup

```bash
supabase secrets set MEDIA_CLEANUP_SECRET=<long random value>
supabase functions deploy media-cleanup --no-verify-jwt
```

Then add two secrets in the dashboard under Integrations > Vault, and run `schedule_media_cleanup`:

| Vault secret | Value |
| --- | --- |
| `project_url` | Project URL |
| `media_cleanup_secret` | The same value as `MEDIA_CLEANUP_SECRET` |

The function checks the secret itself, which is why the gateway check is off. Nothing is deleted until both Vault secrets exist.

### 6. Run

```bash
flutter pub get
flutter run --dart-define-from-file=env.json
```

### Release builds

Create `android/key.properties` (ignored by git) with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Then build every release file with one command, in PowerShell on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File tool\build_release.ps1 -OutputDir <release folder>
```

Always use this script for release files, never `flutter build` by hand: an APK built without `--dart-define-from-file=env.json` starts but cannot connect to the server. The script:

1. stops if `env.json` is missing or one of its keys is empty, or if `android/key.properties` is missing;
2. builds one APK per processor type, the universal APK and the app bundle, all with `--dart-define-from-file=env.json`;
3. checks every file: the compiled app (`lib/*/libapp.so`) contains the Supabase host and the Google client ID from `env.json`, the processor types are the expected ones, the version code and name match `pubspec.yaml`, and the signature is valid and made with the upload key. It prints only OK or FAIL per check, never a value;
4. copies the files to the release folder only if every check passed (other files there are kept).

`-VerifyOnly` checks the files already in `build/app/outputs` without building or copying.

Every GitHub release has three files, always with the same names because the website and this page link to them through `releases/latest/download`:

| Built file | Release file |
| --- | --- |
| `app-arm64-v8a-release.apk` | `doodle-rooms-arm64.apk` |
| `app-armeabi-v7a-release.apk` | `doodle-rooms-armv7.apk` |
| `app-release.apk` | `doodle-rooms-universal.apk` |

The script also copies the app bundle as `doodle-rooms.aab`, for Google Play; it is not a GitHub release file.

## License

[MIT](LICENSE) © 2026 Taha Ammar (Jix)

The Readex Pro font is licensed under the [SIL Open Font License 1.1](assets/fonts/OFL.txt). The Google logo belongs to Google and is used for the sign-in button only.

## Author

**Taha Ammar (Jix)** · GitHub [@itsjix1](https://github.com/itsjix1) · [jixcontact1@gmail.com](mailto:jixcontact1@gmail.com)
