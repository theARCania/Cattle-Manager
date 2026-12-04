# Krishna Gir Gaushala

An Android-first, offline dairy (milking and breeding) herd manager for a Gir herd, built with Flutter. Farm records are stored locally in SQLite; the app does not require an account or network connection.

## Run and build

Run these commands from this directory:

```shell
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --release
```

The release APK is written to `build/app/outputs/flutter-apk/app-release.apk`. The generated Android project uses its debug signing key for release builds until a production keystore is configured.

## First launch and data

On first launch the app seeds its local database (`cattle_v2.db`) from `assets/data/herd.csv`, an export of the farm's Google Sheet (Name, Tag, Stage, AI Date, Check, Due Date, Ai/Bull, D.O.B, Mother, Father, Lact., Lact. Date). All cattle are Gir; sex comes from the stage (M-Wnr, M-Calf and Bull are male).

Screens: Home (Total Cattle Count), Herd, Milk (daily herd total plus Sunday cow-wise entry) and More (Sold cattle, backup and restore, CSV export in the sheet layout).

Breeding rules: Check = AI + 75 days, Due Date = AI + 285 days.

Dates are stored as ISO calendar dates and displayed as `dd/MM/yy`, like the sheet.
