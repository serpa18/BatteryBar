import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var notchController: NotchWindowController!
    private var settingsWindow: NSWindow?

    private let settings = AppSettings.shared
    private let manager = DeviceManager()
    private let notifications = NotificationService()
    private var selectedSettingsTab: SettingsTab = .general

    private var cancellables = Set<AnyCancellable>()
    private var refreshTimer: Timer?
    private var outsideClickMonitor: Any?

    private var previousCharging: [String: Bool] = [:]
    private var pulsedLowDeviceIDs: Set<String> = []
    private var knownReadableIDs: Set<String> = []
    private var startupCompleted = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = buildMainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let hostingController = NSHostingController(
            rootView: PopoverView(
                manager: manager,
                settings: settings,
                onRefresh: { [weak self] in self?.refreshNow() },
                onRequestPermission: { [weak self] in self?.requestPermission() },
                onOpenSettings: { [weak self] tab in self?.openSettings(tab: tab) },
                onQuit: { NSApp.terminate(nil) }
            )
        )
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        popover.contentViewController = hostingController

        notchController = NotchWindowController(
            manager: manager,
            settings: settings,
            onRefresh: { [weak self] in self?.refreshNow() },
            onRequestPermission: { [weak self] in self?.requestPermission() },
            onOpenSettings: { [weak self] tab in self?.openSettings(tab: tab) },
            onQuit: { NSApp.terminate(nil) }
        )

        manager.onReading = { [weak self] device, reading in
            guard let self else { return }
            let name = self.settings.displayName(for: device, state: self.manager.states[device.id])
            self.notifications.evaluate(
                deviceID: device.id,
                name: name,
                reading: reading,
                threshold: self.settings.lowBatteryThreshold,
                enabled: self.settings.notifyLowBattery
            )
            self.evaluateIslandPulse(for: device, name: name, reading: reading)
        }

        Publishers.CombineLatest(manager.$devices, manager.$states)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in self?.updateStatusBar() }
            .store(in: &cancellables)

        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.updateStatusBar()
                }
            }
            .store(in: &cancellables)

        settings.$refreshIntervalSeconds
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleTimer() }
            .store(in: &cancellables)

        settings.$enableDynamicIsland
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncChromeVisibility()
            }
            .store(in: &cancellables)

        settings.$showMenuBarIcon
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncChromeVisibility()
            }
            .store(in: &cancellables)

        settings.$notchScreenPreference
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.notchController.updateScreenMetrics()
            }
            .store(in: &cancellables)

        manager.start()
        manager.refresh()
        scheduleTimer()
        updateStatusBar()
        syncChromeVisibility()

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.startupCompleted = true
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopOutsideClickMonitor()
        refreshTimer?.invalidate()
    }

    @objc private func handleWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.manager.refresh()
        }
    }

    private func scheduleTimer() {
        refreshTimer?.invalidate()
        let interval = max(30, settings.refreshIntervalSeconds)
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.manager.refresh()
            }
        }
        timer.tolerance = min(15, interval * 0.1)
        refreshTimer = timer
    }

    private func syncChromeVisibility() {
        statusItem.isVisible = settings.showMenuBarIcon || !settings.enableDynamicIsland
        notchController.updateVisibility()
    }

    private func evaluateIslandPulse(for device: DetectedPeripheral, name: String, reading: BatteryReading) {
        let wasCharging = previousCharging[device.id] ?? false
        let isCharging = reading.charging == true
        previousCharging[device.id] = isCharging

        let isNewReadable = !knownReadableIDs.contains(device.id)
        knownReadableIDs.insert(device.id)

        if isCharging || reading.percent > settings.lowBatteryThreshold + 10 {
            pulsedLowDeviceIDs.remove(device.id)
        }

        if isCharging && !wasCharging {
            notchController.triggerPulse(
                IslandPulseEvent(
                    icon: "bolt.fill",
                    tint: .green,
                    title: name,
                    detail: "\(reading.percent)% Carregando"
                )
            )
            return
        }

        if !isCharging && reading.percent <= settings.lowBatteryThreshold && !pulsedLowDeviceIDs.contains(device.id) {
            pulsedLowDeviceIDs.insert(device.id)
            notchController.triggerPulse(
                IslandPulseEvent(
                    icon: "battery.25",
                    tint: reading.percent <= 10 ? .red : .orange,
                    title: "Bateria baixa",
                    detail: "\(reading.percent)%"
                )
            )
            return
        }

        if startupCompleted && isNewReadable {
            notchController.triggerPulse(
                IslandPulseEvent(
                    icon: device.kind.symbol,
                    tint: .green,
                    title: name,
                    detail: "\(reading.percent)%"
                )
            )
        }
    }

    private func updateStatusBar() {
        guard let button = statusItem?.button else { return }
        let primary = manager.primaryDevice(preferredID: settings.preferredDeviceID)
        StatusBarRenderer.render(
            button: button,
            devices: manager.devices,
            states: manager.states,
            preferredDeviceID: settings.preferredDeviceID,
            style: settings.menuBarStyle,
            threshold: settings.lowBatteryThreshold,
            primaryDevice: primary
        )
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu(sender)
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            manager.refresh()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            startOutsideClickMonitor()
        }
    }

    private func showContextMenu(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
        }
        let menu = NSMenu()
        let refreshItem = NSMenuItem(title: "Atualizar agora", action: #selector(refreshNow), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let settingsItem = NSMenuItem(title: "Ajustes…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Encerrar BatteryBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        sender.performClick(nil)
        statusItem.menu = nil
    }

    func popoverDidClose(_ notification: Notification) {
        stopOutsideClickMonitor()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                if self?.popover.isShown == true {
                    self?.popover.performClose(nil)
                }
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    @objc private func refreshNow() {
        manager.refresh()
    }

    @objc private func openSettingsFromMenu() {
        openSettings(tab: .general)
    }

    private func openSettings(tab: SettingsTab) {
        if popover.isShown {
            popover.performClose(nil)
        }
        selectedSettingsTab = tab

        if let existing = settingsWindow {
            existing.contentViewController = NSHostingController(
                rootView: SettingsView(
                    manager: manager,
                    settings: settings,
                    selectedTab: Binding(
                        get: { self.selectedSettingsTab },
                        set: { self.selectedSettingsTab = $0 }
                    )
                )
            )
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let view = SettingsView(
            manager: manager,
            settings: settings,
            selectedTab: Binding(
                get: { self.selectedSettingsTab },
                set: { self.selectedSettingsTab = $0 }
            )
        )
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Ajustes do BatteryBar"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func requestPermission() {
        DeviceManager.requestInputMonitoringAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func buildMainMenu() -> NSMenu {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Ajustes…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
            .target = self
        appMenu.addItem(withTitle: "Atualizar agora", action: #selector(refreshNow), keyEquivalent: "r")
            .target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Encerrar BatteryBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Janela")
        windowMenu.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu

        return mainMenu
    }
}
