import Combine
import Foundation

enum MenuBarDisplayStyle: String, CaseIterable, Identifiable, Codable {
    case batteryWithPercent
    case deviceIconWithPercent
    case allDevices
    case iconOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .batteryWithPercent: return "Ícone de bateria + porcentagem"
        case .deviceIconWithPercent: return "Ícone do periférico + porcentagem"
        case .allDevices: return "Todos os dispositivos com leitura"
        case .iconOnly: return "Somente ícone"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Keys {
        static let menuBarStyle = "menuBarStyle"
        static let refreshIntervalSeconds = "refreshIntervalSeconds"
        static let notifyLowBattery = "notifyLowBattery"
        static let lowBatteryThreshold = "lowBatteryThreshold"
        static let preferredDeviceID = "preferredDeviceID"
        static let showUnsupportedReceivers = "showUnsupportedReceivers"
        static let customNames = "customNames"
        static let enableDynamicIsland = "enableDynamicIsland"
        static let notchScreenPreference = "notchScreenPreference"
        static let expandIslandOnHover = "expandIslandOnHover"
        static let enableLiveActivityPulse = "enableLiveActivityPulse"
        static let showMenuBarIcon = "showMenuBarIcon"
    }

    private let defaults = UserDefaults.standard

    @Published var menuBarStyle: MenuBarDisplayStyle {
        didSet { defaults.set(menuBarStyle.rawValue, forKey: Keys.menuBarStyle) }
    }

    @Published var refreshIntervalSeconds: TimeInterval {
        didSet { defaults.set(refreshIntervalSeconds, forKey: Keys.refreshIntervalSeconds) }
    }

    @Published var notifyLowBattery: Bool {
        didSet { defaults.set(notifyLowBattery, forKey: Keys.notifyLowBattery) }
    }

    @Published var lowBatteryThreshold: Int {
        didSet { defaults.set(lowBatteryThreshold, forKey: Keys.lowBatteryThreshold) }
    }

    @Published var preferredDeviceID: String {
        didSet { defaults.set(preferredDeviceID, forKey: Keys.preferredDeviceID) }
    }

    @Published var showUnsupportedReceivers: Bool {
        didSet { defaults.set(showUnsupportedReceivers, forKey: Keys.showUnsupportedReceivers) }
    }

    @Published var customNames: [String: String] {
        didSet { defaults.set(customNames, forKey: Keys.customNames) }
    }

    @Published var enableDynamicIsland: Bool {
        didSet { defaults.set(enableDynamicIsland, forKey: Keys.enableDynamicIsland) }
    }

    @Published var notchScreenPreference: String {
        didSet { defaults.set(notchScreenPreference, forKey: Keys.notchScreenPreference) }
    }

    @Published var expandIslandOnHover: Bool {
        didSet { defaults.set(expandIslandOnHover, forKey: Keys.expandIslandOnHover) }
    }

    @Published var enableLiveActivityPulse: Bool {
        didSet { defaults.set(enableLiveActivityPulse, forKey: Keys.enableLiveActivityPulse) }
    }

    @Published var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon) }
    }

    static let refreshOptions: [(title: String, seconds: TimeInterval)] = [
        ("1 minuto", 60),
        ("2 minutos", 120),
        ("5 minutos", 300),
        ("10 minutos", 600),
    ]

    static let thresholdOptions: [Int] = [10, 15, 20, 25, 30]

    private init() {
        if let rawStyle = defaults.string(forKey: Keys.menuBarStyle),
           let parsed = MenuBarDisplayStyle(rawValue: rawStyle) {
            self.menuBarStyle = parsed
        } else {
            self.menuBarStyle = .batteryWithPercent
        }

        let storedInterval = defaults.double(forKey: Keys.refreshIntervalSeconds)
        self.refreshIntervalSeconds = storedInterval > 0 ? storedInterval : 120

        if defaults.object(forKey: Keys.notifyLowBattery) != nil {
            self.notifyLowBattery = defaults.bool(forKey: Keys.notifyLowBattery)
        } else {
            self.notifyLowBattery = true
        }

        let storedThreshold = defaults.integer(forKey: Keys.lowBatteryThreshold)
        self.lowBatteryThreshold = (10...30).contains(storedThreshold) ? storedThreshold : 20

        self.preferredDeviceID = defaults.string(forKey: Keys.preferredDeviceID) ?? ""

        if defaults.object(forKey: Keys.showUnsupportedReceivers) != nil {
            self.showUnsupportedReceivers = defaults.bool(forKey: Keys.showUnsupportedReceivers)
        } else {
            self.showUnsupportedReceivers = true
        }

        self.customNames = (defaults.dictionary(forKey: Keys.customNames) as? [String: String]) ?? [:]

        if defaults.object(forKey: Keys.enableDynamicIsland) != nil {
            self.enableDynamicIsland = defaults.bool(forKey: Keys.enableDynamicIsland)
        } else {
            self.enableDynamicIsland = true
        }

        self.notchScreenPreference = defaults.string(forKey: Keys.notchScreenPreference) ?? ""

        if defaults.object(forKey: Keys.expandIslandOnHover) != nil {
            self.expandIslandOnHover = defaults.bool(forKey: Keys.expandIslandOnHover)
        } else {
            self.expandIslandOnHover = true
        }

        if defaults.object(forKey: Keys.enableLiveActivityPulse) != nil {
            self.enableLiveActivityPulse = defaults.bool(forKey: Keys.enableLiveActivityPulse)
        } else {
            self.enableLiveActivityPulse = true
        }

        if defaults.object(forKey: Keys.showMenuBarIcon) != nil {
            self.showMenuBarIcon = defaults.bool(forKey: Keys.showMenuBarIcon)
        } else {
            self.showMenuBarIcon = true
        }
    }

    func displayName(for device: DetectedPeripheral, state: PeripheralState?) -> String {
        if let custom = customNames[device.vidPidKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return custom
        }
        return state?.resolvedModelName ?? device.defaultName
    }

    func setCustomName(_ name: String, for vidPidKey: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            customNames.removeValue(forKey: vidPidKey)
        } else {
            customNames[vidPidKey] = trimmed
        }
    }
}
