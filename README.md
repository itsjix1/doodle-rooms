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

## Features

- **Live drawing** for two to four people on one board: strokes appear while they are being drawn, with everyone's pen position and presence.
- **Pen, marker and eraser** with a colour picker, undo and redo, pan and zoom up to 5x.
- **Private rooms** joined with a 6-character code, and **voice chat** inside them.
- **Public boards** found through quick match.
- **Finish by vote**: a board is finished when more than half of its members agree, and stays in their profiles.
- **Drafts**: unsaved strokes survive closing the app or losing the connection.
- **Guest mode** with a practice canvas, no account needed.
- **Accounts** with email and a 6-digit code, or native Google sign-in. Accounts can be deleted in the app.
- **Arabic and English**, with full right-to-left layout.

## Download

Android 7.0 or newer. These links always give the newest release:

| File | For |
| --- | --- |
| [`doodle-rooms-arm64.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-arm64.apk) | Recommended: almost every phone since 2017 |
| [`doodle-rooms-armv7.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-armv7.apk) | Older 32-bit phones |
| [`doodle-rooms-universal.apk`](https://github.com/itsjix1/doodle-rooms/releases/latest/download/doodle-rooms-universal.apk) | Any device, but a much larger download |

All of them are signed with the same key and can replace each other without losing anything.

## Screenshots

<!--
  Add the images to docs/screenshots/ and replace each placeholder cell with:
  <img src="docs/screenshots/home.png" width="220" alt="Home screen">
-->

| Home | Drawing together | Voice chat | Finished board |
| :---: | :---: | :---: | :---: |
| _Placeholder: home.png_ | _Placeholder: room.png_ | _Placeholder: voice.png_ | _Placeholder: finished.png_ |

## Tech stack

| Area | Tools |
| --- | --- |
| App | Flutter, Dart, Riverpod, go_router |
| Backend | Supabase: Postgres, Auth, Realtime, Edge Functions (Deno) |
| Voice | LiveKit (WebRTC) |
| Drawing | `CustomPainter`, `perfect_freehand` |
| Localization | gen-l10n with ARB files (Arabic, English) |

## Architecture

### App

The code is organised by feature. Each feature has up to four layers, and the presentation layer never sees backend errors or types:

```
lib/
  core/            Config, router, theme, localization, shared widgets
  features/
    auth/          Sign-up, email codes, Google sign-in, account completion
    boards/        Create, join, quick match, members, finish votes
    canvas/        Drawing engine: model, gestures, rendering, saving, drafts
    live/          Realtime protocol, presence, remote strokes and pens
    voice/         LiveKit room, microphone permission, voice controls
    home/ profile/ community/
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

A drawing is an append-only log of vector strokes, not an image. Points are stored in logical units on a 1080 x 1440 canvas, so a board looks the same on every screen. The client generates the stroke IDs and the server assigns the order (`seq`). Saved strokes never change, so loading is a paged read by `seq`.

### Realtime protocol

Each board has one private Supabase Realtime channel. Policies on `realtime.messages` let only its members join and send.

1. While someone draws, the app sends `stroke_begin`, batches of new points in `stroke_points`, and `stroke_end`. Receivers simplify the points exactly like the sender, so a stroke looks the same before and after it is saved.
2. `strokes_saved`, `strokes_add` and `stroke_remove` keep unsaved strokes in step through saving, redo and undo.
3. On every join, the app sends `sync_request` to get the others' unsaved strokes, and fetches committed strokes after the last `seq` it has. This repairs gaps after a lost connection.

4. `member_removed` tells the room that someone was removed or left. It is only a hint: the app it names asks the server before it closes the room.

Messages carry a protocol version. Anything malformed, over the size limits or from a non-member is ignored.

### Voice

```
App ──(Supabase JWT, board ID)──▶ voice-token Edge Function
                                    │ verifies the JWT
                                    │ calls voice_access() as the user
                                    ▼
App ◀──(LiveKit URL and token)── signs a token for that board's room
App ──(WebRTC audio)──▶ LiveKit
```

`voice_access()` requires a live private board and membership, and limits each user to 20 tokens a minute. A token is valid for one hour, for one room, and for microphone audio only.

When an admin removes a member, the admin's app calls the same function with `action: "kick"`. `voice_kick_access()` checks that the caller is an admin of that board and that the target is no longer a member, and the function then disconnects them with LiveKit's `RemoveParticipant`.

## Key engineering decisions

- **Vectors instead of pixels.** Strokes stay small to send and sharp at any zoom. Ramer–Douglas–Peucker simplification removes points that would not be visible.
- **IDs made on the client.** Retrying a save after a lost response cannot duplicate strokes, and duplicates from any realtime path are ignored by ID.
- **Two-layer rendering.** Finished strokes are cached as an image and only the active ones are painted each frame. When zoomed in, the visible part is rendered again at full resolution.
- **The database is the authority.** Seat limits, votes, roles and rate limits are enforced in Postgres, so a modified client cannot get around them.
- **Board codes are treated like passwords.** They come from a cryptographic random source with rejection sampling, without characters that look alike.
- **Broadcast for live, Postgres for truth.** Live messages may be lost. Committed strokes are always recovered from the database.
- **Shared boards outlive accounts.** Deleting an account hands its shared boards to another member and keeps the strokes without an author.

## Security

- No secrets in the app or this repository. The app only contains the Supabase URL, the publishable key and the Google web client ID. LiveKit credentials exist only as Edge Function secrets.
- Functions that are not meant for clients have their `execute` privilege revoked, and every `security definer` function has an empty `search_path`.
- Guessing board codes is slow: after 10 failed joins in 10 minutes, a user cannot join by code until the window passes. The database counts them, also when many requests arrive at once.
- Birth dates are used only for the 13+ check. No function or policy returns them to other users.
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
- **There are no bans.** A removed member who still has the board code can join again.

Please report security problems to [jixcontact1@gmail.com](mailto:jixcontact1@gmail.com) instead of opening a public issue.

## Testing

| Suite | Tests | Covers |
| --- | ---: | --- |
| Flutter | 399 | Domain rules, repositories, live and voice sessions, and whole-app widget flows with fake backends |
| Migrations ([PGlite](https://pglite.dev)) | 31 | Applies the real migrations to an in-process Postgres with a stubbed `auth` schema, and tests account deletion, the join limit and the voice kick checks |
| Edge Function (Deno) | 18 | Request checks, error mapping, the permissions inside the voice token, and removing people from voice |

```bash
flutter analyze
flutter test

cd supabase/tests && npm ci && npm test

cd supabase/functions/voice-token && deno task test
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

### 3. Authentication

- **Email:** turn on email confirmation and use the templates in `supabase/email_templates`. They send the 6-digit code.
- **Google:** enable the provider with the web client ID and keep "Skip nonce checks" off. In Google Cloud, add an Android OAuth client for `com.jix.doodle_rooms` with the SHA-1 of each signing key you use (debug and release).

### 4. Voice

```bash
supabase link --project-ref <project-ref>
supabase secrets set LIVEKIT_URL=<url> LIVEKIT_API_KEY=<key> LIVEKIT_API_SECRET=<secret>
supabase functions deploy voice-token --no-verify-jwt
```

The function verifies the JWT itself, which is why the gateway check is off.

### 5. Run

```bash
flutter pub get
flutter run --dart-define-from-file=env.json
```

### Release builds

Create `android/key.properties` (ignored by git) with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`, then run:

```bash
flutter build apk --release --split-per-abi --dart-define-from-file=env.json
flutter build apk --release --dart-define-from-file=env.json
flutter build appbundle --release --dart-define-from-file=env.json
```

The first command makes one small APK per processor type, the second one universal APK. Every GitHub release has three files, always with the same names because the website and this page link to them through `releases/latest/download`:

| Built file | Release file |
| --- | --- |
| `app-arm64-v8a-release.apk` | `doodle-rooms-arm64.apk` |
| `app-armeabi-v7a-release.apk` | `doodle-rooms-armv7.apk` |
| `app-release.apk` | `doodle-rooms-universal.apk` |

Without `android/key.properties`, release builds are signed with the debug key and the build prints a warning.

## Roadmap

- **Challenge rooms:** timed drawing prompts.
- **Scrapbook:** private boards that friends fill over time.
- **Community:** share finished boards.

## License

[MIT](LICENSE) © 2026 Taha Ammar (Jix)

The Readex Pro font is licensed under the [SIL Open Font License 1.1](assets/fonts/OFL.txt). The Google logo belongs to Google and is used for the sign-in button only.

## Author

**Taha Ammar (Jix)** · GitHub [@itsjix1](https://github.com/itsjix1) · [jixcontact1@gmail.com](mailto:jixcontact1@gmail.com)
