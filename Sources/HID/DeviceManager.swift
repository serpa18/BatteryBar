import Combine
import Foundation
import IOKit.hid

@MainActor
final class DeviceManager: ObservableObject {
    @Published private(set) var devices: [DetectedPeripheral] = []
    @Published private(set) var states: [String: PeripheralState] = [:]
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var needsInputMonitoringPermission: Bool = false

    var onReading: ((DetectedPeripheral, BatteryReading) -> Void)?

    private let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let readQueue = DispatchQueue(label: "com.gabrielserpa.BatteryBar.hidread", qos: .utility)
    private var pendingRebuild: DispatchWorkItem?
    private var refreshInFlight = false
    private var refreshQueued = false

    init() {
        IOHIDManagerSetDeviceMatching(hidManager, nil)
    }

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, { context, _, _, _ in
            guard let context else { return }
            let manager = Unmanaged<DeviceManager>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                manager.scheduleRebuild()
            }
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, { context, _, _, _ in
            guard let context else { return }
            let manager = Unmanaged<DeviceManager>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                manager.scheduleRebuild()
            }
        }, context)

        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        rebuild()
    }

    func allCollections() -> [HIDDeviceInfo] {
        let rawDevices = (IOHIDManagerCopyDevices(hidManager) as? Set<IOHIDDevice>) ?? []
        return rawDevices.flatMap(HIDDeviceInfo.collections(of:)).sorted {
            ($0.vendorID, $0.productID, $0.usagePage, $0.usage) < ($1.vendorID, $1.productID, $1.usagePage, $1.usage)
        }
    }

    func detect() -> [DetectedPeripheral] {
        Self.choose(allCollections())
    }

    static func choose(_ collections: [HIDDeviceInfo]) -> [DetectedPeripheral] {
        var bestByPhysicalKey: [String: (rank: (Int, Int), device: DetectedPeripheral)] = [:]
        var orderedKeys: [String] = []

        for info in collections {
            guard let driver = DriverRegistry.match(info) else { continue }
            let physicalKey = String(format: "%04x:%04x:%08x", info.vendorID, info.productID, info.locationID)
            let collectionRank = (info.usagePage == 0xFF02 && info.usage == 0x0002) ? 0 : (info.isPrimaryCollection ? 1 : 2)
            let rank = (driver.priority, collectionRank)

            if let existing = bestByPhysicalKey[physicalKey], existing.rank <= rank {
                continue
            }
            if bestByPhysicalKey[physicalKey] == nil {
                orderedKeys.append(physicalKey)
            }

            let device = DetectedPeripheral(
                id: "\(physicalKey):\(driver.id)",
                vendorID: info.vendorID,
                productID: info.productID,
                locationID: info.locationID,
                defaultName: driver.displayName(for: info),
                brand: driver.brand(for: info),
                kind: driver.kind(for: info),
                connection: driver.connection,
                supportsBatteryTelemetry: driver.supportsTelemetry,
                telemetryNote: driver.telemetryNote(for: info),
                info: info,
                driver: driver
            )
            bestByPhysicalKey[physicalKey] = (rank, device)
        }

        return orderedKeys.compactMap { bestByPhysicalKey[$0]?.device }.sorted { lhs, rhs in
            if lhs.supportsBatteryTelemetry != rhs.supportsBatteryTelemetry {
                return lhs.supportsBatteryTelemetry && !rhs.supportsBatteryTelemetry
            }
            return lhs.defaultName.localizedCaseInsensitiveCompare(rhs.defaultName) == .orderedAscending
        }
    }

    private func scheduleRebuild() {
        pendingRebuild?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.rebuild()
        }
        pendingRebuild = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func rebuild() {
        let detected = detect()
        let previousIDs = Set(devices.map(\.id))
        devices = detected
        let currentIDs = Set(detected.map(\.id))
        states = states.filter { currentIDs.contains($0.key) }
        if currentIDs != previousIDs {
            refresh()
        }
    }

    func refresh(completion: (() -> Void)? = nil) {
        if refreshInFlight {
            refreshQueued = true
            completion?()
            return
        }

        let snapshot = devices
        guard !snapshot.isEmpty else {
            needsInputMonitoringPermission = false
            completion?()
            return
        }

        refreshInFlight = true
        isRefreshing = true

        readQueue.async { [weak self] in
            var results: [(DetectedPeripheral, DriverReadResult)] = []
            results.reserveCapacity(snapshot.count)

            for device in snapshot {
                let result = device.driver.read(device.info)
                results.append((device, result))
            }

            DispatchQueue.main.async {
                guard let self else {
                    completion?()
                    return
                }
                for (device, result) in results {
                    self.apply(result, to: device)
                }
                self.needsInputMonitoringPermission = self.states.values.contains { $0.permissionRequired }
                self.refreshInFlight = false
                self.isRefreshing = false
                completion?()

                if self.refreshQueued {
                    self.refreshQueued = false
                    self.refresh()
                }
            }
        }
    }

    private func apply(_ result: DriverReadResult, to device: DetectedPeripheral) {
        guard devices.contains(where: { $0.id == device.id }) else { return }
        var state = states[device.id] ?? PeripheralState()

        switch result {
        case .reading(let reading):
            state.percent = reading.percent
            state.charging = reading.charging
            state.voltageMV = reading.voltageMV
            state.resolvedModelName = reading.deviceName ?? state.resolvedModelName
            state.updatedAt = Date()
            state.isAsleep = false
            state.permissionRequired = false
            states[device.id] = state
            onReading?(device, reading)

        case .asleepOrNoResponse:
            state.isAsleep = state.percent != nil
            state.permissionRequired = false
            states[device.id] = state

        case .permissionDenied:
            state.permissionRequired = true
            state.isAsleep = false
            states[device.id] = state

        case .unsupported:
            state.permissionRequired = false
            state.isAsleep = false
            states[device.id] = state
        }
    }

    func primaryDevice(preferredID: String) -> DetectedPeripheral? {
        if !preferredID.isEmpty, let chosen = devices.first(where: { $0.id == preferredID }) {
            return chosen
        }
        let withReadings = devices.filter { states[$0.id]?.percent != nil }
        if let lowest = withReadings.min(by: { (states[$0.id]?.percent ?? 101) < (states[$1.id]?.percent ?? 101) }) {
            return lowest
        }
        return devices.first(where: \.supportsBatteryTelemetry) ?? devices.first
    }

    static func checkInputMonitoringAccess() -> Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    @discardableResult
    static func requestInputMonitoringAccess() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    func loadPreviewData(devices: [DetectedPeripheral], states: [String: PeripheralState]) {
        self.devices = devices
        self.states = states
        self.needsInputMonitoringPermission = false
        self.isRefreshing = false
    }
}
