import Foundation
import IOKit
import IOKit.hid

struct NativeBluetoothDriver: BatteryDriver {
    let id = "native-bluetooth"
    let priority = 30
    let connection: ConnectionType = .bluetooth

    private static let supportedUsages: Set<Int> = [0x01, 0x02, 0x06]

    func matches(_ info: HIDDeviceInfo) -> Bool {
        guard !info.isInternal,
              info.usagePage == 0x01,
              Self.supportedUsages.contains(info.usage) else {
            return false
        }
        if Self.batteryPercent(info) != nil {
            return true
        }
        return info.transport.localizedCaseInsensitiveContains("Bluetooth") && !info.product.isEmpty
    }

    func displayName(for info: HIDDeviceInfo) -> String {
        info.product.isEmpty ? "Periférico Bluetooth" : info.product
    }

    func brand(for info: HIDDeviceInfo) -> String {
        info.manufacturer.isEmpty ? "Bluetooth" : info.manufacturer
    }

    func kind(for info: HIDDeviceInfo) -> DeviceKind {
        DeviceKind.infer(product: info.product, usagePairs: info.usagePairs) ?? (info.isKeyboard ? .keyboard : .mouse)
    }

    func read(_ info: HIDDeviceInfo) -> DriverReadResult {
        if let percent = Self.batteryPercent(info), (0...100).contains(percent) {
            return .reading(BatteryReading(percent: percent, charging: nil))
        }
        if let reading = PmsetAccessoryBattery.reading(forProduct: info.product) {
            return .reading(reading)
        }
        return .asleepOrNoResponse
    }

    static func batteryPercent(_ info: HIDDeviceInfo) -> Int? {
        let service = info.service
        guard service != IO_OBJECT_NULL else { return nil }
        if let direct = searchProperty(service, "BatteryPercent") as? Int {
            return direct
        }
        return siblingBatteryPercent(info)
    }

    private static func searchProperty(_ service: io_service_t, _ key: String) -> Any? {
        IORegistryEntrySearchCFProperty(
            service,
            kIOServicePlane,
            key as CFString,
            kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively)
        )
    }

    private static func siblingBatteryPercent(_ info: HIDDeviceInfo) -> Int? {
        guard info.locationID != 0 else { return nil }
        let matching = IOServiceMatching(kIOHIDDeviceKey) as NSMutableDictionary
        matching[kIOHIDVendorIDKey] = info.vendorID
        matching[kIOHIDProductIDKey] = info.productID

        var iterator: io_iterator_t = IO_OBJECT_NULL
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            let location = (IORegistryEntryCreateCFProperty(
                service,
                kIOHIDLocationIDKey as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? Int) ?? 0

            if location == info.locationID,
               let percent = searchProperty(service, "BatteryPercent") as? Int {
                return percent
            }
        }
        return nil
    }
}

private enum PmsetAccessoryBattery {
    private static let lock = NSLock()
    private static var cachedAt: Date = .distantPast
    private static var cachedReadings: [String: BatteryReading] = [:]
    private static let ttl: TimeInterval = 3.0

    static func reading(forProduct product: String) -> BatteryReading? {
        let key = product.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }

        lock.lock()
        defer { lock.unlock() }

        if Date().timeIntervalSince(cachedAt) > ttl {
            cachedReadings = fetchReadings()
            cachedAt = Date()
        }
        return cachedReadings[key]
    }

    private static func fetchReadings() -> [String: BatteryReading] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "accps"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return [:]
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let output = String(data: data, encoding: .utf8) else {
            return [:]
        }

        guard let regex = try? NSRegularExpression(pattern: #"^\s*-(.+?)\s+\(id=\d+\)\s+(\d+)%(.*)$"#) else {
            return [:]
        }

        var result: [String: BatteryReading] = [:]
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .newlines)
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            guard let match = regex.firstMatch(in: line, range: range),
                  match.numberOfRanges >= 4,
                  let nameRange = Range(match.range(at: 1), in: line),
                  let pctRange = Range(match.range(at: 2), in: line),
                  let suffixRange = Range(match.range(at: 3), in: line) else {
                continue
            }

            let name = String(line[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if name.lowercased().hasPrefix("internalbattery") {
                continue
            }
            guard let percent = Int(line[pctRange]), (0...100).contains(percent) else {
                continue
            }

            let suffix = String(line[suffixRange]).lowercased()
            let charging: Bool?
            if suffix.contains("not charging") || suffix.contains("discharging") {
                charging = false
            } else if suffix.contains("charging") {
                charging = true
            } else {
                charging = nil
            }

            result[name.lowercased()] = BatteryReading(percent: percent, charging: charging)
        }
        return result
    }
}
