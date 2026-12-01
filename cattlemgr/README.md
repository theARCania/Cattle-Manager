# Cattle Manager

An Android-first, offline cattle and dairy herd manager built with Flutter. Farm records are stored locally in SQLite; the app does not require an account or network connection.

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

The app seeds its local database from `assets/data/cattle_manager_normalized_import.csv` on first launch. That supplied file contains 65 cattle records, including untagged and sold animals. Seed completion is recorded locally so clearing the herd does not silently re-import it on the next launch.

The Data screen can import normalized `.csv` and `.xlsx` files, share an Excel workbook or cattle CSV, create and restore a full JSON backup, add sample Gir and Suvarna Kapila animals, or clear local records. The native Android file picker is used for import and the system share sheet is used for exported files.

Dates are stored as ISO calendar dates and displayed as `DD/MM/YYYY`.
