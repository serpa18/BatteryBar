import Foundation
import UserNotifications

@MainActor
final class NotificationService {
    private var notifiedDeviceIDs: Set<String> = []
    private var authorizationRequested = false

    private var canUseUserNotifications: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    func requestAuthorizationIfNeeded() {
        guard canUseUserNotifications, !authorizationRequested else { return }
        authorizationRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(
        deviceID: String,
        name: String,
        reading: BatteryReading,
        threshold: Int,
        enabled: Bool
    ) {
        if reading.charging == true || reading.percent > threshold + 10 {
            notifiedDeviceIDs.remove(deviceID)
            return
        }

        guard enabled, canUseUserNotifications else { return }
        guard reading.percent <= threshold, !notifiedDeviceIDs.contains(deviceID) else { return }

        notifiedDeviceIDs.insert(deviceID)
        requestAuthorizationIfNeeded()

        let content = UNMutableNotificationContent()
        content.title = "Bateria baixa"
        content.body = "\(name) está com \(reading.percent)% de bateria."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "battery-low-\(deviceID)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
