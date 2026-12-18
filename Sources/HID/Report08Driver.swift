import Foundation

struct Report08Driver: BatteryDriver {
    let id = "report08-24g"
    let priority = 20
    let connection: ConnectionType = .rf24

    static let frameLength = 17
    static let batteryCommand: UInt8 = 0x04

    private static let models: [Int: (name: String, brand: String, tenths: Bool)] = [
        (0x25A7 << 16) | 0xFA7E: ("Redragon Invader Pro", "Redragon", true),
        (0x25A7 << 16) | 0xFA7B: ("Fantech Helios Go XD5", "Fantech", false),
        (0x25A7 << 16) | 0xFA7C: ("Fantech Helios Go XD5", "Fantech", false),
        (0x3367 << 16) | 0x1961: ("Endgame Gear XM2we", "Endgame Gear", false),
        (0x260D << 16) | 0x1074: ("DAREU A950", "DAREU", false),
        (0x260D << 16) | 0x1084: ("DAREU Wireless Mouse", "DAREU", false),
    ]

    func matches(_ info: HIDDeviceInfo) -> Bool {
        let key = (info.vendorID << 16) | info.productID
        return Self.models[key] != nil
            && info.usagePage == 0xFF02
            && info.usage == 0x0002
            && info.maxFeatureReportSize >= Self.frameLength
    }

    func displayName(for info: HIDDeviceInfo) -> String {
        Self.models[(info.vendorID << 16) | info.productID]?.name ?? "Mouse sem fio 2.4 GHz"
    }

    func brand(for info: HIDDeviceInfo) -> String {
        Self.models[(info.vendorID << 16) | info.productID]?.brand ?? (info.manufacturer.isEmpty ? "2.4 GHz" : info.manufacturer)
    }

    func kind(for info: HIDDeviceInfo) -> DeviceKind { .mouse }

    func read(_ info: HIDDeviceInfo) -> DriverReadResult {
        let tenths = Self.models[(info.vendorID << 16) | info.productID]?.tenths ?? false
        switch HIDChannel.open(info) {
        case .failure(.permissionDenied):
            return .permissionDenied
        case .failure:
            return .asleepOrNoResponse
        case .success(let channel):
            let req = Self.request()
            for _ in 0..<2 {
                if let reading = channel.listen(
                    timeout: 0.5,
                    send: { channel.setFeature(reportID: req[0], req) },
                    accept: { Self.parse($0, tenths: tenths) }
                ) {
                    return .reading(reading)
                }
                if let raw = channel.getFeature(reportID: 0x08, length: Self.frameLength),
                   let reading = Self.parse(raw, tenths: tenths) {
                    return .reading(reading)
                }
            }
            return .asleepOrNoResponse
        }
    }

    static func request() -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: frameLength)
        frame[0] = 0x08
        frame[1] = batteryCommand
        frame[16] = checksum(frame[0..<16])
        return frame
    }

    static func checksum(_ bytes: ArraySlice<UInt8>) -> UInt8 {
        UInt8(truncatingIfNeeded: 0x55 &- bytes.reduce(0) { $0 &+ Int($1) })
    }

    static func parse(_ r: [UInt8], tenths: Bool) -> BatteryReading? {
        guard r.count >= 8, r[0] == 0x09 || r[0] == 0x08, r[1] == batteryCommand else { return nil }
        if r.count >= frameLength, checksum(r[0..<16]) != r[16] { return nil }
        if r[0] == 0x09, r[2] != 0 { return nil }
        let raw = Int(r[6])
        let level = tenths ? raw * 10 : raw
        guard raw >= 1, level <= 100, r[7] <= 1 else { return nil }
        return BatteryReading(percent: level, charging: r[7] == 1)
    }
}
