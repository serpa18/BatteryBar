# Battery Protocols Technical Reference

BatteryBar performs **strictly read-only** battery and status queries. It never writes DPI, polling rate, keymap, RGB, or firmware settings to peripherals.

## 1. CompX 2.4 GHz Protocol (`CompxDriver.swift`)

Used by modern CompX / CX wireless mice receivers (including Redragon `3554:F5D5`, VXE, ATK, LAMZU, AJAZZ, Kysona, Attack Shark, etc.).

- **HID Collection:** Usage Page `0xFF02`, Usage `0x0002` (expanded from `kIOHIDDeviceUsagePairsKey` because `PrimaryUsagePage` is typically `0x0001` Generic Desktop Mouse).
- **Minimum Output Report Size:** `16` bytes (or `17` bytes including leading Report ID `0x08`).
- **Ignored Keyboard Receivers:** `3554:FA09` (and generic devices whose output report size is not `16...17`, such as 20-byte keyboard receivers).

### Request Frame (17 bytes, Output Report `0x08`)

```text
Byte  0:    0x08  (Report ID)
Byte  1:    0x04  (Command: GetBatteryLevel)
Bytes 2..15: 0x00 (Padding)
Byte  16:   Checksum = (0x55 - (0x08 + sum(payload[0..14]))) & 0xFF = 0x49
```

### Response Frame (17 bytes, Input Report `0x08`)

After stripping optional leading Report ID `0x08` (`p` = 16 bytes):

- Verify `p[15] == checksum(p[0..<15])`.
- Verify `p[0] == 0x04` and `p[1] == 0x00`.
- `p[5]`: battery percentage (`1...100`; `0` indicates mouse is asleep / no link).
- `p[6]`: charging flag (`0` = discharging, `1` or `2` = charging / full).
- `(p[7] << 8) | p[8]`: optional cell voltage in millivolts (`2500...4500` mV).

---

## 2. Report `0x08` Feature Protocol (`Report08Driver.swift`)

Used by receivers such as Redragon Invader Pro (`25A7:FA7E`), Fantech Helios Go XD5 (`25A7:FA7B/FA7C`), Endgame Gear XM2we (`3367:1961`), and DAREU (`260D:1074/1084`).

- **HID Collection:** `0xFF02:0x0002`, `MaxFeatureReportSize >= 17`.
- **Request:** 17-byte Feature Report `0x08` (`[0x08, 0x04, 0x00..., checksum]`, where `checksum = (0x55 - sum(frame[0..<16])) & 0xFF`).
- **Response:** Input or Feature Report starting with `0x09` or `0x08`, `r[1] == 0x04`, `r[6]` = level (multiplied by `10` for tenths-encoded devices like `25A7:FA7E`), `r[7]` = charging (`0` or `1`).

---

## 3. Bluetooth & BLE (`NativeBluetoothDriver.swift`)

Handles two distinct macOS Bluetooth battery paths:

1. **Classic / Apple IORegistry (`BatteryPercent`):**
   - Recursively searches `BatteryPercent` on the HID service and sibling HID interfaces sharing `(vendorID, productID, locationID)`.
2. **Bluetooth Low Energy Battery Service `0x180F` (`PmsetAccessoryBattery`):**
   - Many BLE keyboards and mice (such as the Redragon Kumara Pro `BT5.0 KB`, `000E:3412`) do not mirror `BatteryPercent` into IORegistry `IOHIDDevice` nodes; instead, macOS `bluetoothd` exposes them through `IOPSCopyPowerSourcesByType(4)` / `/usr/bin/pmset -g accps`.
   - `NativeBluetoothDriver` caches `/usr/bin/pmset -g accps` for 3 seconds per refresh cycle and matches accessory entries by product name.

---

## 4. Standard HID Battery (`StandardHIDBatteryDriver.swift`)

Reads `IOHIDElement` values matching:
- Usage Page `0x06`, Usage `0x20` (`Battery Strength`)
- Usage Page `0x85`, Usage `0x66` (`RemainingCapacity`)

Normalized using `IOHIDElementGetLogicalMin` / `IOHIDElementGetLogicalMax`.

---

## 5. Known Non-Telemetry 2.4 GHz Receivers (`KnownReceiverDriver.swift`)

- **`25A7:FA70`** (CompX/Areson 2.4 GHz receiver used by keyboards such as Redragon Kumara Pro / Fizz Pro / APS Pro): `getFeature(0x06)` returns static device bytes (`06 00 02 00 00 00 xx xx`) and no battery telemetry is exposed over 2.4 GHz RF.
- **`3554:FA09`**: CompX keyboard receiver without battery telemetry.
