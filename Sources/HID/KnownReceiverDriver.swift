import Foundation

struct KnownReceiverDriver: BatteryDriver {
    let id = "known-receiver-unsupported"
    let priority = 90
    let connection: ConnectionType = .rf24
    let supportsTelemetry = false

    private static let knownUnsupported: [Int: (name: String, brand: String, kind: DeviceKind)] = [
        (0x25A7 << 16) | 0xFA70: ("Redragon 2.4 GHz", "Redragon", .keyboard),
        (0x3554 << 16) | 0xFA09: ("Teclado 2.4 GHz (CompX)", "CompX", .keyboard),
    ]

    func matches(_ info: HIDDeviceInfo) -> Bool {
        let key = (info.vendorID << 16) | info.productID
        guard Self.knownUnsupported[key] != nil else { return false }
        // Prefer the vendor interface (0xFF02:0x0002) if present, else primary collection
        return (info.usagePage == 0xFF02 && info.usage == 0x0002) || info.isPrimaryCollection
    }

    func displayName(for info: HIDDeviceInfo) -> String {
        Self.knownUnsupported[(info.vendorID << 16) | info.productID]?.name ?? "Receptor 2.4 GHz"
    }

    func brand(for info: HIDDeviceInfo) -> String {
        Self.knownUnsupported[(info.vendorID << 16) | info.productID]?.brand ?? (info.manufacturer.isEmpty ? "2.4 GHz" : info.manufacturer)
    }

    func kind(for info: HIDDeviceInfo) -> DeviceKind {
        Self.knownUnsupported[(info.vendorID << 16) | info.productID]?.kind ?? .keyboard
    }

    func telemetryNote(for info: HIDDeviceInfo) -> String? {
        "Sem telemetria via 2.4 GHz · use Bluetooth para ver %"
    }

    func read(_ info: HIDDeviceInfo) -> DriverReadResult {
        .unsupported
    }

    /// Used only by `--probe` diagnostic to inspect raw feature report 0x06 if accessible.
    static func probeRawFeature06(_ info: HIDDeviceInfo) -> String {
        switch HIDChannel.open(info) {
        case .failure(.permissionDenied):
            return "kIOReturnNotPermitted (permissão Monitoramento de Entrada necessária)"
        case .failure(.serviceUnavailable):
            return "serviço IOKit indisponível"
        case .failure(.openFailed(let code)):
            return "falha ao abrir canal (IOReturn=\(code))"
        case .success(let channel):
            if let bytes = channel.getFeature(reportID: 0x06, length: max(8, info.maxFeatureReportSize)) {
                return bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            }
            return "getFeature(0x06) retornou nil"
        }
    }
}
