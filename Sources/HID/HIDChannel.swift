import Foundation
import IOKit
import IOKit.hid

final class HIDChannel {
    enum OpenFailure: Error {
        case serviceUnavailable
        case permissionDenied
        case openFailed(IOReturn)
    }

    let device: IOHIDDevice
    private let inputBuffer: UnsafeMutablePointer<UInt8>
    private let inputBufferSize = 1024
    private var received: [[UInt8]] = []
    private let runLoopMode = "com.gabrielserpa.BatteryBar.hid" as CFString

    static func open(_ info: HIDDeviceInfo) -> Result<HIDChannel, OpenFailure> {
        let service = info.service
        guard service != IO_OBJECT_NULL,
              let device = IOHIDDeviceCreate(kCFAllocatorDefault, service) else {
            return .failure(.serviceUnavailable)
        }

        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        if result == kIOReturnNotPermitted {
            return .failure(.permissionDenied)
        }
        guard result == kIOReturnSuccess else {
            return .failure(.openFailed(result))
        }
        return .success(HIDChannel(device: device))
    }

    private init(device: IOHIDDevice) {
        self.device = device
        self.inputBuffer = .allocate(capacity: inputBufferSize)
    }

    deinit {
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        inputBuffer.deallocate()
    }

    @discardableResult
    func setOutput(reportID: UInt8, _ data: [UInt8]) -> Bool {
        IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(reportID), data, data.count) == kIOReturnSuccess
    }

    @discardableResult
    func setFeature(reportID: UInt8, _ data: [UInt8]) -> Bool {
        IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(reportID), data, data.count) == kIOReturnSuccess
    }

    func getFeature(reportID: UInt8, length: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: length)
        if reportID != 0 {
            buffer[0] = reportID
        }
        var size = CFIndex(length)
        let status = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(reportID), &buffer, &size)
        guard status == kIOReturnSuccess, size > 0 else { return nil }
        return Array(buffer.prefix(Int(size)))
    }

    func listen<T>(
        timeout: TimeInterval,
        reportID: UInt8? = nil,
        send: () -> Void = {},
        accept: ([UInt8]) -> T?
    ) -> T? {
        guard let runLoop = CFRunLoopGetCurrent() else { return nil }
        received.removeAll(keepingCapacity: true)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceScheduleWithRunLoop(device, runLoop, runLoopMode)
        IOHIDDeviceRegisterInputReportCallback(
            device,
            inputBuffer,
            inputBufferSize,
            { context, _, _, _, _, report, length in
                guard let context, length > 0 else { return }
                let channel = Unmanaged<HIDChannel>.fromOpaque(context).takeUnretainedValue()
                let bytes = Array(UnsafeBufferPointer(start: report, count: length))
                channel.received.append(bytes)
            },
            context
        )

        defer {
            IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, inputBufferSize, nil, nil)
            IOHIDDeviceUnscheduleFromRunLoop(device, runLoop, runLoopMode)
        }

        send()
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            while !received.isEmpty {
                let report = received.removeFirst()
                if let reportID, report.first != reportID { continue }
                if let value = accept(report) {
                    return value
                }
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { return nil }
            CFRunLoopRunInMode(CFRunLoopMode(runLoopMode), min(remaining, 0.05), true)
        }
    }
}
