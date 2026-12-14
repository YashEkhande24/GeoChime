<p align="center">
  <img src="assets/icon/app_icon.png" width="112" alt="GeoChime Icon" />
</p>

<h1 align="center">GeoChime</h1>

<p align="center">
  <strong>Location-based alarms for Android — wake up at your stop, never miss a turn.</strong><br/>
  100% free &bull; Offline-first GPS &bull; Flutter UI + Native Kotlin reliability core
</p>

<p align="center">
  <a href="https://github.com/YashEkhande24/GeoChime/releases"><img src="https://img.shields.io/badge/release-v1.0.0-26A69A?style=flat-square" alt="Release v1.0.0" /></a>
  <img src="https://img.shields.io/badge/platform-Android%208.0%2B-071013?style=flat-square" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/license-MIT-4DB6AC?style=flat-square" alt="MIT License" />
</p>

---

## Features

- **Map-First Interface:** Full-bleed OpenStreetMap & Carto basemaps (**Auto**, **Clean**, **Midnight**, **Classic**) with frosted-glass controls and pulsing radius rings.
- **Drop & Pinch Radius Creator:** Tap anywhere on the map or search via free Photon (Komoot) geocoding; resize trigger zones (`100 m – 5 km`) with quick presets and haptic feedback.
- **Arrive & Leave Triggers:** Wake up before your train/bus stop, or get reminded when leaving home/work.
- **2× Pre-Alert Zone:** Optional heads-up notification before you enter the main alarm radius.
- **Headphone-First Escalation:** Rings in wired/Bluetooth headphones for 12 seconds before escalating to the phone speaker, with gradual volume fade-in and `USAGE_ALARM` silent-mode override.
- **Wake-Up Challenges (Heavy Sleeper Mode):** Optional **Quick Math** or **Shake Phone** check on the lock screen—or standard **Slide to Dismiss** + **Snooze Closer (Half Radius)**.
- **Multi-Stop Chained Alarms:** Automatically arm your next stop as soon as the current stop is dismissed.
- **Commute Automation & QoL:**
  - **Saved Favorites Bar** for 1-tap arm/disarm
  - **Keep Armed** (repeat mode), **10s Dwell Guard**, and **Scheduled Time Windows**
  - **Bluetooth Auto-Arm** when earbuds or car Bluetooth connect
  - **GPS-Lost / Tunnel Alert** watchdog if signal drops for 3+ minutes
  - **Home Screen Widget** & **Quick Settings Tile** with live distance
  - **Shareable Pins & QR Codes** (`geochime://pin?...` deep links)

---

## Architecture

| Layer | Technology |
| :--- | :--- |
| **UI & State** | Flutter (Material 3), `flutter_map`, Riverpod, `qr_flutter` |
| **Geocoding** | Photon (Komoot) OpenStreetMap API (no API keys) |
| **Local Storage** | SQLite (`sqflite`) + Native `SharedPreferences` sync |
| **Background Engine** | Kotlin `LocationTrackingService` (`FusedLocationProviderClient` with adaptive `6s / 30s / 120s` polling) |
| **Lock-Screen Alarm** | Kotlin `AlarmService` + `AlarmActivity` (`FullScreenIntent`, `USAGE_ALARM`, accelerometer & math challenges) |
| **System Integration** | `GeoChimeWidgetProvider`, `GeoChimeTileService`, `BluetoothReceiver`, `BootReceiver` |

---

## Getting Started

### Download APK
Grab the latest `GeoChime-v1.0.0.apk` from the [Releases](https://github.com/YashEkhande24/GeoChime/releases) page.

### Build from Source
```bash
git clone https://github.com/YashEkhande24/GeoChime.git
cd GeoChime
flutter pub get
flutter test
flutter build apk --release
```

---

## Author

Made by **Yash Ekhande** — released under the [MIT License](LICENSE).
