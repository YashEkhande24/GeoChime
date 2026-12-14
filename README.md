<p align="center">
  <img src="assets/icon/app_icon.png" width="104" alt="GeoChime Icon" />
</p>

<h1 align="center">GeoChime</h1>

<p align="center">
  Location-based alarm app for Android. Built with Flutter and Kotlin.
</p>

<p align="center">
  <a href="https://github.com/YashEkhande24/GeoChime/releases"><img src="https://img.shields.io/badge/release-v1.0.0-26A69A?style=flat-square" alt="Release v1.0.0" /></a>
  <img src="https://img.shields.io/badge/platform-Android%208.0%2B-071013?style=flat-square" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/license-MIT-4DB6AC?style=flat-square" alt="MIT License" />
</p>

## Features

- **Map & Search:** OpenStreetMap and Carto basemaps (Auto, Clean, Midnight, Classic) with Photon place search.
- **Configurable Radius:** Set trigger zones from 100 m to 5 km by tapping the map or searching.
- **Arrive & Leave Triggers:** Ring when entering a zone or when leaving one.
- **Pre-Alert Notification:** Optional heads-up alert at 2x the target radius.
- **Headphone-First Audio:** Plays through wired or Bluetooth headphones for 12 seconds before switching to the phone speaker, with volume fade-in and silent-mode override (`USAGE_ALARM`).
- **Dismiss Challenges:** Choose between Slide to Dismiss, Quick Math, or Shake Phone on the lock screen, plus a half-radius snooze option.
- **Chained Alarms:** Automatically enable a follow-up stop when the current alarm is dismissed.
- **Schedules & Filters:** Keep-armed repeat mode, 10-second dwell check, and time windows.
- **Automation & System UI:** Saved favorites bar, Bluetooth auto-arm on connect, 3-minute GPS-lost warning, home screen widget, and Quick Settings tile.
- **Pin Sharing:** Share and import `geochime://pin?...` links and QR codes.

## Stack

| Part | Implementation |
| :--- | :--- |
| UI & State | Flutter, `flutter_map`, Riverpod, `qr_flutter` |
| Search | Photon (Komoot) |
| Local Storage | SQLite (`sqflite`) and `SharedPreferences` |
| Location Service | Kotlin `LocationTrackingService` (`FusedLocationProviderClient` at 6s / 30s / 120s intervals) |
| Alarm & Lock Screen | Kotlin `AlarmService` and `AlarmActivity` (`FullScreenIntent`, accelerometer, math check) |
| Android Integrations | `GeoChimeWidgetProvider`, `GeoChimeTileService`, `BluetoothReceiver`, `BootReceiver` |

## Install & Build

Download `GeoChime-v1.0.0.apk` from [Releases](https://github.com/YashEkhande24/GeoChime/releases), or build from source:

```bash
git clone https://github.com/YashEkhande24/GeoChime.git
cd GeoChime
flutter pub get
flutter test
flutter build apk --release
```

## License

Made by **Yash Ekhande**. [MIT License](LICENSE).
