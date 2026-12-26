# ЛАД for Android

Live public transport for Lviv, in Flutter. Data comes from `https://api.lad.lviv.ua` (code in `../timetable-api-node`), the basemap from `tiles.lad.lviv.ua`.

```bash
flutter pub get
flutter test
flutter run
make apk
```

The APK lands in `build/app/outputs/flutter-apk/lad-<version>.apk`, with the version from `pubspec.yaml`. Android builds need JDK 21 and `ANDROID_HOME`.

## Layout

- `lib/api.dart`, `models.dart`, `logic.dart`, `store.dart`: data, no UI.
- `lib/shell.dart`: one map shared by every screen, and the screen stack above it.
- `lib/map_view.dart`, `widgets.dart`: map drawing and the Figma components.
- `lib/screens/`: one file per screen.
- `tool/make_style.mjs`: regenerates `assets/map/style.json` (run from `../timetable-frontend`).

## Analytics

Every tap that changes something, and every screen opened, goes through `track(event, params)` from `App.of(context)`. In `lib/main.dart` it only prints in debug builds; connect Firebase or another service there.

## Font

[Road UA](assets/fonts) © Andriy Konstantynov, [CC BY-ND 4.0](https://creativecommons.org/licenses/by-nd/4.0/). The files are unmodified and must stay so.
