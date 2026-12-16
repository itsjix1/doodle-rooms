# Doodle Rooms

A collaborative drawing app where friends sketch together on shared boards in
real time. Arabic is the primary language, with full right-to-left support and
an English option.

> Status: project foundation. Includes the theme, localization, navigation and
> the home screen layout. Accounts, rooms and drawing come in later phases.

## Tech stack

- [Flutter](https://flutter.dev) (Android first, iOS later)
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod) for state management
- [go_router](https://pub.dev/packages/go_router) for navigation
- `flutter_localizations` + `intl` with gen-l10n (ARB files) for Arabic and English
- [Readex Pro](https://github.com/googlefonts/readexpro) font, bundled under the SIL Open Font License

## Project structure

```
lib/
  main.dart                 App entry point
  app.dart                  MaterialApp, theme, locales and router
  core/
    localization/           Active locale provider
    router/                 Routes and the tab shell
    theme/                  Colors, radii and ThemeData
    widgets/                Shared widgets (nav bar, buttons, labels)
  features/
    home/                   Home screen, its widgets and sample data
    create/ join/ community/ profile/   Placeholder screens
  l10n/                     ARB files and generated localizations
assets/fonts/               Readex Pro TTF files and OFL.txt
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

Run on a connected Android device or emulator:

```bash
flutter devices
flutter run -d <device-id>
```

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
