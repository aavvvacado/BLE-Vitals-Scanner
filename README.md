# BLE Vitals Scanner (Sensio Intern Assignment)

A premium, production-grade Flutter application designed to discover nearby BLE medical sensors, connect to them, and stream real-time vitals (Heart Rate, SpO2, and Body Temperature). Built with a state-of-the-art dark-mode aesthetic, micro-animations, real-time plotting, and comprehensive session diagnostics.

---

## 🌟 Premium Features & Architecture Highlights

### 🧪 Dual-Mode Operations: Real BLE + High-Fidelity Simulator
Since the assignment constraints allow simulating BLE peripherals to streamline evaluation, the app features a **Simulation Mode Toggle** directly on the scan screen:
* **Simulation Mode (Default)**: Leverages a high-fidelity virtual GATT environment built entirely in Dart. It simulates dynamic BLE advertisements, connection handshakes, MTU negotiations, GATT service discovery, and publishes a periodic stream of raw vital data bytes (Heart Rate, SpO2, Temp, and high-frequency ECG/PPG waveforms) directly to standard characteristic channels.
* **Real BLE Mode**: Interacts directly with physical hardware using the `flutter_reactive_ble` package, handles runtime permissions, and reads/writes/subscribes to GATT descriptors.

### 📈 Live Vitals Dashboard & Electrocardiogram (ECG) Wave
* **Heart Rate Panel**: Coral pink theme featuring a pulsating heart icon that dynamically scales and speeds up/down relative to the actual heart rate stream.
* **Oxygen Saturation (SpO2) Panel**: Neon cyan layout with dynamic indicators mapping optimal/warning ranges.
* **Body Temperature Panel**: Golden amber layout with status markers (Normal, Feverish, Hypothermia).
* **Live Running Graph**: A gorgeous clinical-style running curve built with `fl_chart` plotting the streamed ECG wave in real-time.

### 📂 Action Center & Logging
* **Diagnostic CSV Logs**: A custom `LoggerService` caches connection events and data payloads. Users can export these logs in CSV format at any time using standard native sharing.
* **Persistent Connection History**: Keeps a historical record of all previous device connections, calculating session durations and metric averages (e.g. Average Heart Rate and SpO2), stored securely in a local JSON archive.
* **Auto-Reconnect**: Automatically detects unexpected link drop-offs and initiates reconnect retries every 3 seconds to keep devices connected.

---

## 🏗️ Architecture Overview

The codebase is engineered strictly following **Clean Architecture**, **SOLID principles**, and separation of concerns. It is divided into two primary directories:

```
lib/
├── core/
│   ├── theme/          # Premium dark-mode design system & visual tokens
│   ├── routing/        # Declarative GoRouter routing mapping with fade transitions
│   └── utils/          # LoggerService & native CSV exporters
└── features/
    └── vitals_scanner/
        ├── domain/
        │   ├── models/       # Structs: BleDevice, VitalData, ConnectionSession
        │   └── repositories/ # Repository contract (BleRepository interface)
        ├── data/
        │   ├── repositories/ # RealBleRepository and SimulatedBleRepository
        │   └── services/     # reactive_ble wrappers and BLE power monitors
        └── presentation/
            ├── providers/    # Riverpod state notifier managers (ConnectionManager)
            ├── screens/      # ScanScreen, DetailScreen, HistoryScreen
            └── widgets/      # Radars, RssiIndicator, VitalsChart, etc.
```

### State Management & Dependency Injection
We use **Riverpod** for state tracking. The `connectionManagerProvider` exposes a robust `StateNotifier` that:
1. Orchestrates BLE connectivity, GATT service navigation, and dynamic vital subscriptions.
2. Directs the active repository instance: automatically hot-swapping between `RealBleRepository` and `SimulatedBleRepository` at runtime based on the **Simulation Mode** state.
3. Decouples repositories from presentation layers, satisfying SOLID interfaces.

---

## ⚡ Setup & Installation

Ensure you have the Flutter SDK installed (`>= 3.10.0`).

### 1. Resolve Dependencies
```bash
flutter pub get
```

### 2. Configure Android Manifest (Done!)
The required Android permissions have been fully configured in `android/app/src/main/AndroidManifest.xml` to support Android 10+ and background operations:
* `BLUETOOTH` & `BLUETOOTH_ADMIN` (Compatibility for older SDKs)
* `BLUETOOTH_SCAN` & `BLUETOOTH_CONNECT` (Android 12+ runtime permissions)
* `ACCESS_FINE_LOCATION` (Required for BLE advertisements scanning)
* `ACCESS_BACKGROUND_LOCATION` (Required to sustain BLE communication when the app is in the background)
* Explicit `<uses-feature android:name="android.hardware.bluetooth_le" android:required="true" />`

### 3. Run the App
To compile and run on your connected device/emulator:
```bash
flutter run
```

### 4. Build Release APK
To compile the final, highly-optimized installable Android package:
```bash
flutter build apk --release
```
*Note: The project gradle configurations have been upgraded to enforce a `minSdkVersion 21` (Android 5.0) which is mandatory for the native BLE libraries.*

---

## ⚙️ Usage of `flutter_reactive_ble`

The repository wrapper `RealBleRepository` maps flutter_reactive_ble streams cleanly into our presentation logic:
* **Scanning**: `_ble.scanForDevices(withServices: [])` emits advertisements mapping to domain `BleDevice` representations.
* **Connection**: `_ble.connectToDevice(...)` tracks states (Connecting -> Connected -> Disconnected) and allows automatic lifecycle subscription cancellation to tear down threads.
* **Service Discovery**: `_ble.discoverServices(deviceId)` queries the GATT structure of the connected device.
* **Subscription**: `_ble.subscribeToCharacteristic(...)` listens to notifications from the vitals characteristic. Raw bytes are parsed using our high-performance mapping:
  ```dart
  // Format: [HeartRate(1B), SpO2(1B), Temp_Int(1B), Temp_Frac(1B), ECG_H(1B), ECG_L(1B)]
  final hr = bytes[0];
  final oxygen = bytes[1];
  final temp = bytes[2] + (bytes[3] / 100.0);
  final ecgVal = ((bytes[4] << 8) | bytes[5]).toSigned(16) / 1000.0;
  ```

---

## 🧠 Issues Faced & Industry-Standard Solutions

### 1. Android 12+ Fine Location and Scan Permissions
* **Issue**: Starting with Android 12, BLE scans fail silently unless the application requests both `BLUETOOTH_SCAN` and `BLUETOOTH_CONNECT` permissions at runtime. Furthermore, background operations require `ACCESS_BACKGROUND_LOCATION`.
* **Solution**: Integrated the `permission_handler` package to explicitly trigger a dynamic request prompt covering Bluetooth and Location parameters simultaneously, with detailed snackbar logs guiding the user on how to enable them if blocked.

### 2. Duplicate Scan Results & RSSI Flutter
* **Issue**: BLE devices emit continuous advertisement packets, leading to duplicate results flooding the scanning stream and causing severe UI list-view flickering and device list jumping.
* **Solution**: Developed a Map-backed deduplication layer inside the repository. Devices are stored by unique ID, and RSSI changes are throttled and sorted descending before pushing updates to the UI, guaranteeing an ultra-smooth 60fps scrolling list.

### 3. Sudden GATT Disconnections & Notification Dropouts
* **Issue**: BLE connections are notoriously unstable, dropping due to range or interference, leaving notification subscriptions orphaned.
* **Solution**: Designed an **Auto-Reconnect Manager** in the StateNotifier. If a connection drops unexpectedly, the manager checks the configurations, logs the event, and triggers automated connection retries every 3 seconds until re-established.

---

## 🚀 Real-World Production Scaling Plans

If deployed as a commercial medical dashboard:
1. **Local Encryption**: Use `flutter_secure_storage` or an encrypted Hive database to encrypt historical vitals logs to comply with HIPAA/GDPR health privacy standards.
2. **Foreground Service Integration**: Wrap the connection in a persistent Flutter Foreground Service with dynamic status bar notifications to prevent the Android OS from murdering the BLE background thread during deep sleep.
3. **Firmware DFU Updates**: Integrate BLE Device Firmware Upgrade (DFU) protocols to allow OTA updates to the vital sensor patches.
4. **Offline Syncing**: Store offline patient sessions and automatically synchronize logs with a central REST API/FHIR server once Wi-Fi or cellular networks are restored.
