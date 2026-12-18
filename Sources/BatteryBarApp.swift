import AppKit
import Foundation

@main
enum BatteryBarMain {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--probe") {
            runProbe()
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    @MainActor
    private static func runProbe() {
        let manager = DeviceManager()
        manager.start()
        CFRunLoopRunInMode(.defaultMode, 0.1, false)

        print("BatteryBar Hardware Probe")
        print("Input Monitoring granted: \(DeviceManager.checkInputMonitoringAccess())")

        let collections = manager.allCollections()
        let nonInternal = collections.filter { !$0.isInternal }
        print("Non-internal HID collections: \(nonInternal.count)")

        let detected = manager.detect()
        print("Matched peripherals: \(detected.count)")
        for device in detected {
            let header = String(
                format: "- [%@] %@ (%@) VID:PID=%04X:%04X Usage=%04X:%04X Out=%d Feat=%d",
                device.driver.id,
                device.defaultName,
                device.connection.label,
                device.vendorID,
                device.productID,
                device.info.usagePage,
                device.info.usage,
                device.info.maxOutputReportSize,
                device.info.maxFeatureReportSize
            )
            print(header)

            let result = device.driver.read(device.info)
            switch result {
            case .reading(let reading):
                let chargeStr = reading.charging.map { $0 ? "charging" : "discharging" } ?? "unknown"
                let mvStr = reading.voltageMV.map { "\($0)mV" } ?? "n/a"
                print("  -> Reading: \(reading.percent)% (\(chargeStr), voltage: \(mvStr))")
            case .asleepOrNoResponse:
                print("  -> Asleep or no response")
            case .permissionDenied:
                print("  -> Permission denied (kIOReturnNotPermitted - Input Monitoring required)")
            case .unsupported:
                print("  -> Unsupported telemetry")
                if device.vendorID == 0x25A7 && device.productID == 0xFA70 {
                    print("  -> Raw getFeature(0x06): \(KnownReceiverDriver.probeRawFeature06(device.info))")
                }
            }
        }
    }
}
