import Foundation

enum DeviceKind: String, Codable, CaseIterable, Sendable {
    case mouse
    case keyboard
    case headset
    case gamepad

    var symbol: String {
        switch self {
        case .mouse: return "computermouse.fill"
        case .keyboard: return "keyboard.fill"
        case .headset: return "headphones"
        case .gamepad: return "gamecontroller.fill"
        }
    }

    var label: String {
        switch self {
        case .mouse: return "Mouse"
        case .keyboard: return "Teclado"
        case .headset: return "Headset"
        case .gamepad: return "Controle"
        }
    }

    static func infer(product: String, usagePairs: [(Int, Int)]) -> DeviceKind? {
        let lower = product.lowercased()
        if lower.contains("headset") || lower.contains("headphone") || lower.contains("ear") {
            return .headset
        }
        if lower.contains("controller") || lower.contains("gamepad") || lower.contains("joystick") {
            return .gamepad
        }
        if lower.contains("keyboard") || lower.contains("teclado") {
            return .keyboard
        }
        if lower.contains("mouse") {
            return .mouse
        }
        let hasMouse = usagePairs.contains { $0.0 == 0x01 && ($0.1 == 0x02 || $0.1 == 0x01) }
        let hasKeyboard = usagePairs.contains { $0.0 == 0x01 && $0.1 == 0x06 }
        if hasMouse && !hasKeyboard { return .mouse }
        if hasKeyboard && !hasMouse { return .keyboard }
        if hasMouse { return .mouse }
        return nil
    }
}

enum ConnectionType: String, Sendable {
    case rf24
    case bluetooth
    case usb

    var label: String {
        switch self {
        case .rf24: return "2.4 GHz"
        case .bluetooth: return "Bluetooth"
        case .usb: return "USB"
        }
    }
}

struct BatteryReading: Sendable, Equatable {
    let percent: Int
    let charging: Bool?
    let voltageMV: Int?
    let deviceName: String?

    init(percent: Int, charging: Bool? = nil, voltageMV: Int? = nil, deviceName: String? = nil) {
        self.percent = max(0, min(100, percent))
        self.charging = charging
        self.voltageMV = voltageMV
        self.deviceName = deviceName
    }
}

enum DriverReadResult: Sendable {
    case reading(BatteryReading)
    case asleepOrNoResponse
    case permissionDenied
    case unsupported
}

struct DetectedPeripheral: Identifiable {
    let id: String
    let vendorID: Int
    let productID: Int
    let locationID: Int
    let defaultName: String
    let brand: String
    let kind: DeviceKind
    let connection: ConnectionType
    let supportsBatteryTelemetry: Bool
    let telemetryNote: String?
    let info: HIDDeviceInfo
    let driver: any BatteryDriver

    var vidPidKey: String {
        String(format: "%04x:%04x", vendorID, productID)
    }

    var vidPidDisplay: String {
        String(format: "%04X:%04X", vendorID, productID)
    }
}

struct PeripheralState: Equatable {
    var percent: Int?
    var charging: Bool?
    var voltageMV: Int?
    var resolvedModelName: String?
    var updatedAt: Date?
    var isAsleep: Bool = false
    var permissionRequired: Bool = false
}
