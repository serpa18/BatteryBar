import Foundation
import IOKit
import IOKit.hid

struct HIDDeviceInfo {
    let hidDevice: IOHIDDevice?
    let vendorID: Int
    let productID: Int
    let locationID: Int
    let usagePage: Int
    let usage: Int
    let primaryUsagePage: Int
    let primaryUsage: Int
    let maxInputReportSize: Int
    let maxOutputReportSize: Int
    let maxFeatureReportSize: Int
    let manufacturer: String
    let product: String
    let transport: String
    let usagePairs: [(Int, Int)]

    var service: io_service_t {
        hidDevice.map(IOHIDDeviceGetService) ?? IO_OBJECT_NULL
    }

    static func preview(
        vendorID: Int,
        productID: Int,
        locationID: Int = 1,
        usagePage: Int = 0xFF02,
        usage: Int = 0x0002,
        manufacturer: String = "",
        product: String = "",
        transport: String = "USB"
    ) -> HIDDeviceInfo {
        HIDDeviceInfo(
            hidDevice: nil,
            vendorID: vendorID,
            productID: productID,
            locationID: locationID,
            usagePage: usagePage,
            usage: usage,
            primaryUsagePage: usagePage,
            primaryUsage: usage,
            maxInputReportSize: 17,
            maxOutputReportSize: 17,
            maxFeatureReportSize: 8,
            manufacturer: manufacturer,
            product: product,
            transport: transport,
            usagePairs: [(usagePage, usage)]
        )
    }

    var isPrimaryCollection: Bool {
        usagePage == primaryUsagePage && usage == primaryUsage
    }

    var isKeyboard: Bool {
        (primaryUsagePage == 0x01 && primaryUsage == 0x06) ||
        usagePairs.contains { $0.0 == 0x01 && $0.1 == 0x06 }
    }

    var isInternal: Bool {
        let t = transport.uppercased()
        if ["FIFO", "SPI", "SPU", "SPMI", "AUDIO"].contains(t) {
            return true
        }
        let lowerProduct = product.lowercased()
        if vendorID == 0x05AC && (lowerProduct.contains("internal") || lowerProduct.contains("apple") && t.isEmpty) {
            return true
        }
        if vendorID == 0 && (t == "FIFO" || lowerProduct.contains("internal")) {
            return true
        }
        return false
    }

    static func collections(of device: IOHIDDevice) -> [HIDDeviceInfo] {
        func intProp(_ key: String) -> Int {
            (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? 0
        }

        func stringProp(_ key: String) -> String {
            (IOHIDDeviceGetProperty(device, key as CFString) as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }

        let vendorID = intProp(kIOHIDVendorIDKey)
        let productID = intProp(kIOHIDProductIDKey)
        let locationID = intProp(kIOHIDLocationIDKey)
        let primaryUsagePage = intProp(kIOHIDPrimaryUsagePageKey)
        let primaryUsage = intProp(kIOHIDPrimaryUsageKey)
        let maxIn = intProp(kIOHIDMaxInputReportSizeKey)
        let maxOut = intProp(kIOHIDMaxOutputReportSizeKey)
        let maxFeat = intProp(kIOHIDMaxFeatureReportSizeKey)
        let manufacturer = stringProp(kIOHIDManufacturerKey)
        let product = stringProp(kIOHIDProductKey)
        let transport = stringProp(kIOHIDTransportKey)

        var pairs: [(Int, Int)] = []
        if let rawPairs = IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Any]] {
            for entry in rawPairs {
                if let p = (entry[kIOHIDDeviceUsagePageKey] as? NSNumber)?.intValue,
                   let u = (entry[kIOHIDDeviceUsageKey] as? NSNumber)?.intValue {
                    pairs.append((p, u))
                }
            }
        }
        if pairs.isEmpty {
            pairs.append((primaryUsagePage, primaryUsage))
        }

        // Deduplicate while keeping primary collection first if present
        var seen = Set<String>()
        var uniquePairs: [(Int, Int)] = []
        for pair in [(primaryUsagePage, primaryUsage)] + pairs {
            let key = "\(pair.0):\(pair.1)"
            if seen.insert(key).inserted {
                uniquePairs.append(pair)
            }
        }

        return uniquePairs.map { pair in
            HIDDeviceInfo(
                hidDevice: device,
                vendorID: vendorID,
                productID: productID,
                locationID: locationID,
                usagePage: pair.0,
                usage: pair.1,
                primaryUsagePage: primaryUsagePage,
                primaryUsage: primaryUsage,
                maxInputReportSize: maxIn,
                maxOutputReportSize: maxOut,
                maxFeatureReportSize: maxFeat,
                manufacturer: manufacturer,
                product: product,
                transport: transport,
                usagePairs: uniquePairs
            )
        }
    }
}
