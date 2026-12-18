import Foundation
import IOKit.hid

struct StandardHIDBatteryDriver: BatteryDriver {
    let id = "standard-hid-battery"
    let priority = 40
    let connection: ConnectionType = .rf24

    func matches(_ info: HIDDeviceInfo) -> Bool {
        guard !info.isInternal, info.isPrimaryCollection, let hidDevice = info.hidDevice else { return false }
        return Self.batteryElements(in: hidDevice).isEmpty == false
    }

    func displayName(for info: HIDDeviceInfo) -> String {
        info.product.isEmpty ? "Periférico HID" : info.product
    }

    func brand(for info: HIDDeviceInfo) -> String {
        info.manufacturer.isEmpty ? "HID" : info.manufacturer
    }

    func kind(for info: HIDDeviceInfo) -> DeviceKind {
        DeviceKind.infer(product: info.product, usagePairs: info.usagePairs) ?? (info.isKeyboard ? .keyboard : .mouse)
    }

    func read(_ info: HIDDeviceInfo) -> DriverReadResult {
        switch HIDChannel.open(info) {
        case .failure(.permissionDenied):
            return .permissionDenied
        case .failure:
            return .asleepOrNoResponse
        case .success(let channel):
            let elements = Self.batteryElements(in: channel.device)
            guard let element = elements.first else { return .asleepOrNoResponse }

            let valuePtr = UnsafeMutablePointer<Unmanaged<IOHIDValue>>.allocate(capacity: 1)
            defer { valuePtr.deallocate() }
            let status = IOHIDDeviceGetValue(channel.device, element, valuePtr)
            guard status == kIOReturnSuccess else {
                return .asleepOrNoResponse
            }
            let hidValue = valuePtr.pointee.takeUnretainedValue()

            let raw = IOHIDValueGetIntegerValue(hidValue)
            let minVal = IOHIDElementGetLogicalMin(element)
            let maxVal = IOHIDElementGetLogicalMax(element)
            let percent: Int
            if maxVal > minVal {
                let normalized = Double(raw - minVal) / Double(maxVal - minVal) * 100.0
                percent = max(0, min(100, Int(normalized.rounded())))
            } else {
                percent = max(0, min(100, raw))
            }
            return .reading(BatteryReading(percent: percent, charging: nil))
        }
    }

    private static func batteryElements(in device: IOHIDDevice) -> [IOHIDElement] {
        guard let elements = IOHIDDeviceCopyMatchingElements(device, nil, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] else {
            return []
        }
        return elements.filter { el in
            let page = Int(IOHIDElementGetUsagePage(el))
            let usage = Int(IOHIDElementGetUsage(el))
            // Telephony / Generic Desktop Battery Strength (0x06:0x20) or Battery System RemainingCapacity (0x85:0x66)
            return (page == 0x06 && usage == 0x20) || (page == 0x85 && usage == 0x66)
        }
    }
}
