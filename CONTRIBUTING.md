# Contributing to BatteryBar

Thank you for your interest in contributing to **BatteryBar**!

## Development Setup

BatteryBar is written in pure **Swift** (`SwiftUI` + `AppKit` + `IOKit`) with **zero external packages or Xcode project dependencies**. You only need macOS 14+ (Apple Silicon) and Xcode Command Line Tools:

```zsh
xcode-select --install
```

### Build & Diagnostics

```zsh
# Build locally without overwriting /Applications/BatteryBar.app
zsh scripts/build.sh --no-install

# Run the hardware probe against connected 2.4 GHz / Bluetooth peripherals
./build/BatteryBar.app/Contents/MacOS/BatteryBar --probe
```

> **Important SwiftUI Toolchain Note:** When compiling with Apple Command Line Tools on macOS 27+, `SwiftUIMacros` is not bundled outside Xcode.app. Avoid `@State` in SwiftUI views — use `@ObservedObject`, `@StateObject` with small `ObservableObject` holders, or `@Binding` so `scripts/build.sh` works with plain `swiftc`.

## Adding Support for a New Device

1. Run `--probe` (and `ioreg -r -c IOHIDDevice -l` if needed) to inspect the device's `VID:PID`, `UsagePage:Usage`, and report sizes (`MaxInputReportSize`, `MaxOutputReportSize`, `MaxFeatureReportSize`).
2. Check if the device already matches an existing driver in `Sources/HID/`:
   - `CompxDriver.swift` (CompX `0xFF02:0x0002`, report `0x08` / command `0x04`, 16/17-byte output reports)
   - `Report08Driver.swift` (`0xFF02:0x0002`, feature report `0x08`, 17 bytes)
   - `NativeBluetoothDriver.swift` (IORegistry `BatteryPercent` or BLE `pmset -g accps`)
   - `StandardHIDBatteryDriver.swift` (standard HID usages `0x06:0x20` / `0x85:0x66`)
3. If adding a new protocol:
   - Implement `BatteryDriver` in `Sources/HID/`.
   - Register it in `DriverRegistry.all` in `Sources/HID/BatteryDriver.swift` with an appropriate `priority`.
   - Document the wire protocol in `docs/PROTOCOLS.md` (read-only battery queries only — never write configuration/DPI/macro packets).
4. Verify a clean build with `zsh scripts/build.sh --no-install` and test `--probe` on real hardware.

## Pull Requests

- Keep UI strings consistent with macOS native terminology (currently `pt-BR`).
- Keep drivers read-only for battery/status queries.
- Include the `--probe` output from real hardware when adding device IDs.
