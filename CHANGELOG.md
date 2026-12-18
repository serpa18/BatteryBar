# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-18

### Added
- Native macOS **Dynamic Island** integrated seamlessly into the MacBook camera notch with concave-ear morphing (`NotchShape`), automatic floating-pill fallback on external displays, radial battery gauges, and Live Activity pulses (charging, low battery, newly connected).
- Native macOS **Menu Bar** status icon + Control Center-style popover (`NSPopover`) and Settings window (`Geral` & `Dispositivos` tabs).
- **2.4 GHz HID Battery Drivers**:
  - `CompxDriver` (`0xFF02:0x0002`, report `0x08` / command `0x04`) for Redragon (`3554:F5D5`, `3554:F55D`, `3554:F55E`), VXE/ATK, LAMZU, AJAZZ, Attack Shark, Kysona, and generic CompX 2.4 GHz receivers, including voltage readout (`mV`).
  - `Report08Driver` for Redragon Invader Pro (`25A7:FA7E`), Fantech, Endgame Gear XM2we, and DAREU.
  - `StandardHIDBatteryDriver` for standard HID Battery Strength / RemainingCapacity devices.
  - `KnownReceiverDriver` fallback recognizing non-telemetry 2.4 GHz receivers (`25A7:FA70`, `3554:FA09`) with helpful guidance.
- **Bluetooth & BLE Battery Support**:
  - `NativeBluetoothDriver` combining IORegistry `BatteryPercent` lookup with `/usr/bin/pmset -g accps` accessory power source parsing for BLE keyboards/mice (e.g., Redragon Kumara Pro `BT5.0 KB`).
- **CLI Diagnostics**: `--probe` flag to list matched HID collections, permissions, and live battery readings.
- **macOS Integration**: Low-battery `UNUserNotificationCenter` alerts with hysteresis, `SMAppService` Launch at Login, custom device renaming, and wake-from-sleep refresh.
