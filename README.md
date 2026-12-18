# BatteryBar

**Native macOS Dynamic Island & Menu Bar battery monitor for 2.4 GHz wireless and Bluetooth peripherals.**

[Leia em Português (pt-BR)](README.pt-BR.md)

BatteryBar brings live battery percentages for wireless gaming mice, keyboards, and Bluetooth peripherals directly to your MacBook's camera notch as an interactive **Dynamic Island** (with automatic floating-pill fallback on external displays) and an Apple-style **Menu Bar** popover — built in 100% native Swift (`SwiftUI` + `AppKit` + `IOKit`) with zero external dependencies.

---

## Screenshots

<p align="center">
  <img src="docs/screenshots/dynamic-island-expanded.svg" alt="BatteryBar Dynamic Island Expanded" width="760" />
</p>

<p align="center">
  <img src="docs/screenshots/dynamic-island-compact.svg" alt="BatteryBar Compact & Live Activity Pulse" width="760" />
</p>

<table>
  <tr>
    <td align="center" width="48%">
      <img src="docs/screenshots/menubar-popover.svg" alt="Menu Bar Popover" width="420" /><br />
      <sub><strong>Menu Bar & Control Center Popover</strong></sub>
    </td>
    <td align="center" width="52%">
      <img src="docs/screenshots/settings.svg" alt="Native macOS Settings" width="380" /><br />
      <sub><strong>Native macOS Settings</strong></sub>
    </td>
  </tr>
</table>

---

## Features

- **Dynamic Island around the Camera Notch**
  - Seamless OLED-black notch integration with concave top ears (`NotchShape`) that frame your MacBook's physical camera.
  - **Compact mode:** Displays up to two live devices side-by-side on the left and right wings of the camera, or device icon + monospaced percentage + mini radial ring gauge.
  - **Expanded mode (hover or click):** Morphs with spring animations into dark translucent cards featuring animated circular battery rings, charging indicators, connection badges (`2.4 GHz` / `Bluetooth`), live battery voltage (`mV` / `V` when reported), and relative update times.
  - **Live Activity pulses:** Briefly widens beside the camera when charging starts, battery drops below your threshold, or a new peripheral connects.
  - **Multi-monitor ready:** Automatically attaches to the MacBook notch display, or renders as a floating pill on non-notch external monitors.
- **Native macOS Menu Bar & Popover**
  - Crisp vector Apple-style template battery icon + monospaced percentage (or peripheral icon / all devices / icon-only).
  - Translucent Control Center-style `NSPopover` and native grouped `Settings` window.
- **System Integration**
  - Low-battery `UNUserNotificationCenter` alerts with hysteresis.
  - Launch at Login (`SMAppService`).
  - Wake-from-sleep automatic refresh and custom per-device renaming.
  - Built-in `--probe` CLI diagnostics for inspecting HID descriptors and live telemetry.

---

## Supported Devices & Protocols

| Driver | Connection | Supported Peripherals / Chipsets | Notes |
| --- | --- | --- | --- |
| `CompxDriver` | 2.4 GHz / USB | **Redragon** (`3554:F5D5`, `3554:F55D`, `3554:F55E`), **VXE / ATK**, **LAMZU**, **Kysona**, **AJAZZ**, **Attack Shark**, and generic CompX `0xFF02:0x0002` receivers | Reads live `%`, charging state, and cell voltage (`mV`) via HID report `0x08` |
| `Report08Driver` | 2.4 GHz | **Redragon Invader Pro** (`25A7:FA7E`), **Fantech Helios Go XD5**, **Endgame Gear XM2we**, **DAREU A950** | Feature report `0x08` (17 bytes) |
| `NativeBluetoothDriver` | Bluetooth / BLE | Any Bluetooth or BLE peripheral (e.g., **Redragon Kumara Pro `BT5.0 KB`**, Apple Magic peripherals, Keychron, etc.) | Combines IORegistry `BatteryPercent` with macOS `pmset -g accps` for BLE Battery Service (`0x180F`) |
| `StandardHIDBatteryDriver` | 2.4 GHz / USB | Devices exposing standard HID `Battery Strength` (`0x06:0x20`) or `RemainingCapacity` (`0x85:0x66`) | Read-only IOHIDElement query |
| `KnownReceiverDriver` | 2.4 GHz | Non-telemetry keyboard dongles (`25A7:FA70`, `3554:FA09`) | Displays helpful note to switch to Bluetooth for battery `%` |

> **Note on `25A7:FA70` receivers (e.g., Redragon Kumara Pro / Fizz Pro):** This specific 2.4 GHz dongle firmware does not transmit battery telemetry over USB RF. Switching your tri-mode keyboard to **Bluetooth (`BT5.0 KB`)** allows BatteryBar to read its live battery percentage automatically while keeping your mouse on 2.4 GHz.

---

## Requirements

- **macOS 14.0+** (Apple Silicon `arm64`)
- **Xcode Command Line Tools** (`xcode-select --install`) — full Xcode is **not** required.

---

## Build & Install

```zsh
git clone https://github.com/serpa18/BatteryBar.git
cd BatteryBar

# Compile, generate AppIcon.icns, ad-hoc sign, and install to /Applications/BatteryBar.app
zsh scripts/build.sh
```

To compile locally into `build/BatteryBar.app` without copying to `/Applications`:

```zsh
zsh scripts/build.sh --no-install
```

Run the app:

```zsh
open /Applications/BatteryBar.app
```

---

## Hardware Diagnostics (`--probe`)

Run `--probe` from Terminal to inspect detected HID collections, Input Monitoring status, and raw battery readings:

```zsh
/Applications/BatteryBar.app/Contents/MacOS/BatteryBar --probe
```

Example output:

```text
BatteryBar Hardware Probe
Input Monitoring granted: true
Non-internal HID collections: 17
Matched peripherals: 2
- [native-bluetooth] BT5.0 KB (Bluetooth) VID:PID=000E:3412 Usage=0001:0006 Out=2 Feat=1
  -> Reading: 80% (unknown, voltage: n/a)
- [compx-24g] Redragon Wireless Mouse (2.4 GHz) VID:PID=3554:F5D5 Usage=FF02:0002 Out=17 Feat=8
  -> Reading: 90% (discharging, voltage: 4060mV)
```

---

## macOS Input Monitoring Permission

Reading vendor HID interfaces on 2.4 GHz USB receivers requires **Input Monitoring** (*Monitoramento de Entrada*) permission in **System Settings > Privacy & Security > Input Monitoring**.

- Click **Permitir acesso** / **Liberar** inside BatteryBar to open the Privacy pane directly.
- **Ad-hoc signing note:** When you recompile locally without an Apple Developer / persistent self-signed certificate, macOS changes the app's CDHash. If macOS keeps blocking HID access after a rebuild even though the toggle looks enabled, remove (`-`) the old entry and re-add (`+`) `/Applications/BatteryBar.app`, or reset the TCC entry:

```zsh
tccutil reset ListenEvent com.gabrielserpa.BatteryBar
```

---

## Architecture

```text
BatteryBar/
├── Resources/
│   └── Info.plist                  # LSUIElement = true (menu-bar / accessory app)
├── Sources/
│   ├── BatteryBarApp.swift         # Entry point & --probe CLI diagnostics
│   ├── AppDelegate.swift           # NSStatusItem, NSPopover, NotchWindowController, timers
│   ├── HID/
│   │   ├── HIDDeviceInfo.swift     # IOHIDDevice metadata & DeviceUsagePairs expansion
│   │   ├── HIDChannel.swift        # Independent per-collection IOHIDDevice channel
│   │   ├── BatteryDriver.swift     # Driver protocol & priority-ordered DriverRegistry
│   │   ├── CompxDriver.swift       # CompX 0xFF02:0x0002 (0x08 / 0x04) protocol
│   │   ├── Report08Driver.swift    # Feature report 0x08 protocol
│   │   ├── NativeBluetoothDriver.swift # IORegistry + pmset BLE battery reader
│   │   ├── StandardHIDBatteryDriver.swift # Standard HID battery usages
│   │   ├── KnownReceiverDriver.swift # Non-telemetry receiver identification
│   │   └── DeviceManager.swift     # Hotplug IOHIDManager & background polling queue
│   ├── Models/
│   │   ├── PeripheralDevice.swift  # Device kinds, readings, and state models
│   │   └── AppSettings.swift       # UserDefaults-backed preferences
│   ├── Services/
│   │   ├── NotificationService.swift # Low-battery alerts with hysteresis
│   │   └── LoginItemService.swift  # SMAppService Launch at Login wrapper
│   └── UI/
│       ├── NotchGeometry.swift     # NSScreen notch detection & Dynamic Island state
│       ├── NotchShape.swift        # Animatable concave-ear notch shape
│       ├── NotchIslandView.swift   # Compact, pulse & expanded Dynamic Island UI
│       ├── NotchWindowController.swift # Borderless non-activating NSPanel & hover tracking
│       ├── StatusBarRenderer.swift # Apple-style vector battery menu bar renderer
│       ├── PopoverView.swift       # Control Center-style menu bar popover
│       └── SettingsView.swift      # Native grouped macOS Settings window
├── docs/
│   └── PROTOCOLS.md                # Technical HID & BLE protocol notes
└── scripts/
    ├── build.sh                    # Zero-Xcode swiftc build, sign & install script
    └── make-icon.swift             # Programmatic AppIcon.icns generator
```

---

## Acknowledgments

- [Wachitugo/cheddar](https://github.com/Wachitugo/cheddar) (MIT) — inspiration and CompX/Report08 HID protocol documentation on macOS IOKit.
- Community reverse-engineering efforts behind `vxe-mouse-battery` and `HaloBattery` (MIT).

## License

Released under the [MIT License](LICENSE).
