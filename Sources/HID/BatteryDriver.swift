import Foundation

protocol BatteryDriver: Sendable {
    var id: String { get }
    var priority: Int { get }
    var connection: ConnectionType { get }
    var supportsTelemetry: Bool { get }

    func matches(_ info: HIDDeviceInfo) -> Bool
    func displayName(for info: HIDDeviceInfo) -> String
    func brand(for info: HIDDeviceInfo) -> String
    func kind(for info: HIDDeviceInfo) -> DeviceKind
    func telemetryNote(for info: HIDDeviceInfo) -> String?
    func read(_ info: HIDDeviceInfo) -> DriverReadResult
}

extension BatteryDriver {
    var supportsTelemetry: Bool { true }
    func telemetryNote(for info: HIDDeviceInfo) -> String? { nil }
}

enum DriverRegistry {
    static let all: [any BatteryDriver] = [
        CompxDriver(),
        Report08Driver(),
        NativeBluetoothDriver(),
        StandardHIDBatteryDriver(),
        KnownReceiverDriver(),
    ].sorted { $0.priority < $1.priority }

    static func match(_ info: HIDDeviceInfo) -> (any BatteryDriver)? {
        for driver in all where driver.matches(info) {
            return driver
        }
        return nil
    }
}
