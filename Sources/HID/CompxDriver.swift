import Foundation

struct CompxDriver: BatteryDriver {
    let id = "compx-24g"
    let priority = 10
    let connection: ConnectionType = .rf24

    static let reportID: UInt8 = 0x08
    static let packetLength = 16
    static let genericOutputSizes = 16...17

    static func key(_ vid: Int, _ pid: Int) -> Int { (vid << 16) | pid }

    private static let knownModels: [Int: (name: String, brand: String, kind: DeviceKind)] = [
        key(0x3554, 0xF5D5): ("Redragon Wireless Mouse", "Redragon", .mouse),
        key(0x3554, 0xF55D): ("Redragon M916 Pro / M913", "Redragon", .mouse),
        key(0x3554, 0xF55E): ("Redragon M991 (USB)", "Redragon", .mouse),
        key(0x3554, 0xF58A): ("VXE Dragonfly R1 Pro / Pro Max", "VXE", .mouse),
        key(0x3554, 0xF58C): ("VXE Dragonfly R1 Pro / Pro Max", "VXE", .mouse),
        key(0x3554, 0xF58E): ("VXE R1 SE+", "VXE", .mouse),
        key(0x3554, 0xF58F): ("VXE R1 SE+", "VXE", .mouse),
        key(0x3554, 0xF50D): ("LAMZU Atlantis V2", "LAMZU", .mouse),
        key(0x3554, 0xF510): ("LAMZU Atlantis / Thorn (4K)", "LAMZU", .mouse),
        key(0x3554, 0xF50F): ("LAMZU Atlantis / Thorn", "LAMZU", .mouse),
        key(0x3554, 0xF57C): ("Kysona M600", "Kysona", .mouse),
        key(0x3554, 0xF57D): ("Kysona M600", "Kysona", .mouse),
        key(0x3554, 0xF567): ("AJAZZ AJ199 4K", "AJAZZ", .mouse),
        key(0x3554, 0xF514): ("AJAZZ AJ179 V2", "AJAZZ", .mouse),
        key(0x3554, 0xFB43): ("Attack Shark X8 Ultra / R11 Ultra", "Attack Shark", .mouse),
        key(0x3554, 0xFB44): ("Attack Shark X8 Ultra / R11 Ultra", "Attack Shark", .mouse),
    ]

    private static let genericVendorIDs: Set<Int> = [0x3554, 0x373B, 0x3710, 0x391D, 0x379A]
    private static let ignoredKeyboardReceivers: Set<Int> = [key(0x3554, 0xFA09)]

    func matches(_ info: HIDDeviceInfo) -> Bool {
        let deviceKey = Self.key(info.vendorID, info.productID)
        guard !Self.ignoredKeyboardReceivers.contains(deviceKey) else { return false }
        guard info.usagePage == 0xFF02 else { return false }

        let isAttackShark = deviceKey == Self.key(0x3554, 0xFB43) || deviceKey == Self.key(0x3554, 0xFB44)
        guard isAttackShark || info.usage == 0x0002 else { return false }
        guard info.maxOutputReportSize >= Self.packetLength else { return false }

        if Self.knownModels[deviceKey] != nil {
            return true
        }
        return Self.genericVendorIDs.contains(info.vendorID) && Self.genericOutputSizes.contains(info.maxOutputReportSize)
    }

    func displayName(for info: HIDDeviceInfo) -> String {
        if let known = Self.knownModels[Self.key(info.vendorID, info.productID)] {
            return known.name
        }
        if !info.product.isEmpty && !info.product.lowercased().contains("2.4g wireless receiver") {
            return info.product
        }
        return "Mouse sem fio 2.4 GHz"
    }

    func brand(for info: HIDDeviceInfo) -> String {
        if let known = Self.knownModels[Self.key(info.vendorID, info.productID)] {
            return known.brand
        }
        return info.manufacturer.isEmpty ? "CompX" : info.manufacturer
    }

    func kind(for info: HIDDeviceInfo) -> DeviceKind {
        if let known = Self.knownModels[Self.key(info.vendorID, info.productID)] {
            return known.kind
        }
        return DeviceKind.infer(product: info.product, usagePairs: info.usagePairs) ?? .mouse
    }

    func read(_ info: HIDDeviceInfo) -> DriverReadResult {
        switch HIDChannel.open(info) {
        case .failure(.permissionDenied):
            return .permissionDenied
        case .failure:
            return .asleepOrNoResponse
        case .success(let channel):
            let request = Self.makeRequest(command: 0x04)
            var sawZeroBattery = false

            for _ in 0..<2 {
                let parsed: ResultStatus? = channel.listen(
                    timeout: 0.6,
                    reportID: Self.reportID,
                    send: {
                        channel.setOutput(reportID: Self.reportID, request)
                    },
                    accept: { raw in
                        Self.parseStatus(raw)
                    }
                )
                switch parsed {
                case .reading(let reading):
                    return .reading(reading)
                case .asleep:
                    sawZeroBattery = true
                case nil:
                    continue
                }
            }

            return sawZeroBattery ? .asleepOrNoResponse : .asleepOrNoResponse
        }
    }

    private enum ResultStatus {
        case reading(BatteryReading)
        case asleep
    }

    static func checksum(_ packet: ArraySlice<UInt8>) -> UInt8 {
        let sum = packet.reduce(0) { $0 &+ Int($1) }
        return UInt8(truncatingIfNeeded: 0x55 &- (Int(reportID) &+ sum))
    }

    static func makeRequest(command: UInt8) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetLength)
        packet[0] = command
        packet[15] = checksum(packet[0..<15])
        return [reportID] + packet
    }

    private static func stripAndValidate(_ raw: [UInt8]) -> [UInt8]? {
        let packet = (raw.first == reportID && raw.count >= packetLength + 1) ? Array(raw.dropFirst()) : raw
        guard packet.count >= packetLength, packet[15] == checksum(packet[0..<15]) else { return nil }
        return packet
    }

    private static func parseStatus(_ raw: [UInt8]) -> ResultStatus? {
        guard let p = stripAndValidate(raw), p[0] == 0x04, p[1] == 0x00 else { return nil }
        let level = Int(p[5])
        if level == 0 {
            return .asleep
        }
        guard (1...100).contains(level) else { return nil }

        let charging: Bool? = p[6] <= 2 ? (p[6] != 0) : nil
        let rawMV = (Int(p[7]) << 8) | Int(p[8])
        let voltageMV = (2500...4500).contains(rawMV) ? rawMV : nil
        return .reading(BatteryReading(percent: level, charging: charging, voltageMV: voltageMV))
    }
}
