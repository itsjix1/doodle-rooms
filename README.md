# Doodle Rooms

A collaborative drawing app where friends sketch together on shared boards in
real time. Arabic is the primary language, with full right-to-left support and
an English option.

> Status: foundation, accounts (email with a 6-digit code, password reset,
> native Google sign-in with an account completion step) and boards: create a
> board, join by code, quick match into a public board, "my boards" on home
> and the room screen with members, and drawing: pen, marker and eraser on a
> shared 1080 x 1440 canvas with pan and zoom, saving to the board and
> unsaved drafts kept on the device. Live drawing with other members comes
> next.

## Tech stack

- [Flutter](https://flutter.dev) (Android first, iOS later)
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod) for state management
- [go_router](https://pub.dev/packages/go_router) for navigation
- [Supabase](https://supabase.com) (`supabase_flutter`) for auth and the database
- [google_sign_in](https://pub.dev/packages/google_sign_in) for native Google sign-in
- [LiveKit](https://livekit.io) (`livekit_client`) for voice chat in private rooms, with a
  Supabase Edge Function issuing the tokens
- `flutter_localizations` + `intl` with gen-l10n (ARB files) for Arabic and English
- [Readex Pro](https://github.com/googlefonts/readexpro) font, bundled under the SIL Open Font License

## Project structure

```
lib/
  main.dart                 App entry point
  app.dart                  MaterialApp, theme, locales and router
  core/
    localization/           Active locale provider
    config/                 Build-time config (env) and the config error screen
    router/                 Routes, auth redirect and the tab shell
    theme/                  Colors, radii and ThemeData
    widgets/                Shared widgets (nav bar, buttons, labels)
  features/
    auth/                   Sign-up, email code, sign-in, password reset,
                            Google sign-in and account completion
    boards/                 Boards (rooms): create, join by code, quick match,
                            room screen and member management
    canvas/                 Drawing engine (model, gestures, rendering),
                            saving strokes and device drafts
    home/                   Home screen and its widgets
    live/                   Live collaboration: strokes, pens and presence
    voice/                  Voice chat in private rooms (LiveKit)
    community/ profile/     Placeholder screens
  l10n/                     ARB files and generated localizations
assets/fonts/               Readex Pro TTF files and OFL.txt
assets/images/              Google "G" logo (Google's pre-approved asset)
supabase/
  migrations/               SQL migrations (apply in the Supabase SQL editor)
  functions/voice-token/    Edge Function issuing LiveKit voice tokens
  email_templates/          Bilingual auth email templates
```

## Getting started

Requirements: Flutter (stable channel) and the Android SDK. Check your setup:

```bash
flutter doctor
```

Install dependencies (this also generates the localization classes):

```bash
flutter pub get
```

Configure the backend: copy `env.example.json` to `env.json` (git-ignored)
and fill in your Supabase project URL and publishable key, and the client ID
of the Google Cloud "Web application" OAuth client:

```json
{
  "SUPABASE_URL": "https://<project-ref>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_...",
  "GOOGLE_WEB_CLIENT_ID": "<id>.apps.googleusercontent.com"
}
```

Apply the SQL files in `supabase/migrations` in order. Boards count as
closed after 7 days without activity; the `schedule_board_expiry`
migration enables pg_cron and runs `public.expire_inactive_boards()` every
hour to also mark them `expired` in the table.

Google sign-in also needs, in Google Cloud, an Android OAuth client for the
package `com.jix.doodle_rooms` with the SHA-1 of your signing key, and in
Supabase, the Google provider enabled with the Web client ID. Keep "Skip
nonce checks" off: the app sends a nonce.

### Voice chat (LiveKit)

Members of a private room can talk in voice. The app asks the `voice-token`
Edge Function for a LiveKit token; the function checks the user's Supabase
JWT, then calls the database function `public.voice_access()` with that JWT
(the user must have a profile and be a member of a live, private board;
at most 20 tokens per user per minute), and signs a microphone-only token
for the room `board-<board_id>`, valid for one hour. The LiveKit URL comes
with the token, so it is not in `env.json`.

1. Apply the `voice_access` migration with the others.
2. Create a LiveKit project (LiveKit Cloud or your own server) and an API
   key for it.
3. Set the function's secrets and deploy it with the
   [Supabase CLI](https://supabase.com/docs/guides/cli):

   ```bash
   supabase login
   supabase link --project-ref <project-ref>
   supabase secrets set \
     LIVEKIT_URL=wss://<your-livekit-host> \
     LIVEKIT_API_KEY=<api-key> \
     LIVEKIT_API_SECRET=<api-secret>
   supabase functions deploy voice-token --no-verify-jwt
   ```

   The function verifies the JWT itself (and rejects anonymous users), so
   the gateway check is turned off; this also works with the new
   asymmetric JWT signing keys. `SUPABASE_URL` and `SUPABASE_ANON_KEY` are
   provided by Supabase.

Run the function's tests (database and LiveKit are stubbed) with
[Deno](https://deno.com) 2:

```bash
cd supabase/functions/voice-token
deno task test
```

Run on a connected Android device or emulator:

```bash
flutter devices
flutter run -d <device-id> --dart-define-from-file=env.json
```

The VS Code launch configurations in `.vscode/launch.json` pass this flag for
you. Without it the app shows a configuration error screen instead of
starting.

## Development

```bash
dart format .
flutter analyze
flutter test
```

### Localization

Strings live in `lib/l10n/app_ar.arb` and `lib/l10n/app_en.arb`. `app_en.arb`
is the template, so add new keys (with a description) there first, then add the
Arabic translation. The Dart classes regenerate on `flutter pub get` or
`flutter gen-l10n`.

## License

The bundled Readex Pro font is licensed under the SIL Open Font License 1.1;
see `assets/fonts/OFL.txt`.
