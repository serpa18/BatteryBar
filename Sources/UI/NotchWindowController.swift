import AppKit
import Combine
import SwiftUI

@MainActor
final class NotchWindowController: NSObject {
    private let panel: NSPanel
    private let state: NotchIslandState
    private let manager: DeviceManager
    private let settings: AppSettings

    private let onRefresh: () -> Void
    private let onRequestPermission: () -> Void
    private let onOpenSettings: (SettingsTab) -> Void
    private let onQuit: () -> Void

    private var expandIntentWork: DispatchWorkItem?
    private var collapseGraceWork: DispatchWorkItem?
    private var shrinkFrameWork: DispatchWorkItem?
    private var outsideClickMonitor: Any?
    private var cancellables = Set<AnyCancellable>()
    private var isVisible = false

    init(
        manager: DeviceManager,
        settings: AppSettings,
        onRefresh: @escaping () -> Void,
        onRequestPermission: @escaping () -> Void,
        onOpenSettings: @escaping (SettingsTab) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.manager = manager
        self.settings = settings
        self.onRefresh = onRefresh
        self.onRequestPermission = onRequestPermission
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit

        let initialScreen = NotchScreenResolver.resolve(preference: settings.notchScreenPreference)
        let initialMetrics = NotchMetrics.from(screen: initialScreen)
        let islandState = NotchIslandState(metrics: initialMetrics)
        self.state = islandState

        let panel = NSPanel(
            contentRect: Self.collapsedFrame(for: initialMetrics),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        self.panel = panel

        super.init()

        let rootView = NotchIslandView(
            state: islandState,
            manager: manager,
            settings: settings,
            onExpandTap: { [weak self] in self?.expandNow() },
            onCollapseTap: { [weak self] in self?.collapseNow() },
            onRefresh: { [weak self] in self?.onRefresh() },
            onRequestPermission: { [weak self] in self?.onRequestPermission() },
            onOpenSettings: { [weak self] tab in self?.onOpenSettings(tab) },
            onQuit: { [weak self] in self?.onQuit() }
        )

        let container = NotchTrackingContainerView(
            rootView: rootView,
            onMouseEntered: { [weak self] in self?.handleMouseEntered() },
            onMouseExited: { [weak self] in self?.handleMouseExited() }
        )
        panel.contentView = container

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        islandState.$pulseEvent
            .receive(on: RunLoop.main)
            .sink { [weak self] event in
                guard let self else { return }
                if event != nil {
                    self.shrinkFrameWork?.cancel()
                    self.updatePanelFrame(animatedToLarge: false, forPulse: true)
                } else if !self.state.isExpanded {
                    self.scheduleFrameShrink()
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func updateVisibility() {
        if settings.enableDynamicIsland {
            updateScreenMetrics()
            if !isVisible {
                panel.orderFrontRegardless()
                isVisible = true
            }
        } else {
            collapseNow()
            panel.orderOut(nil)
            isVisible = false
        }
    }

    func updateScreenMetrics() {
        let screen = NotchScreenResolver.resolve(preference: settings.notchScreenPreference)
        let metrics = NotchMetrics.from(screen: screen)
        state.metrics = metrics
        updatePanelFrame(animatedToLarge: state.isExpanded, forPulse: state.pulseEvent != nil)
    }

    func triggerPulse(_ event: IslandPulseEvent, duration: TimeInterval = 3.5) {
        guard settings.enableDynamicIsland, settings.enableLiveActivityPulse, !state.isExpanded else { return }
        shrinkFrameWork?.cancel()
        updatePanelFrame(animatedToLarge: false, forPulse: true)
        state.showPulse(event, duration: duration)
    }

    @objc private func screensDidChange() {
        updateScreenMetrics()
    }

    // MARK: - Hover & Click State

    private func handleMouseEntered() {
        collapseGraceWork?.cancel()
        collapseGraceWork = nil
        state.isHovered = true

        guard settings.expandIslandOnHover, !state.isExpanded else { return }
        expandIntentWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.expandNow()
            }
        }
        expandIntentWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func handleMouseExited() {
        expandIntentWork?.cancel()
        expandIntentWork = nil
        state.isHovered = false

        guard state.isExpanded else { return }
        collapseGraceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.state.isExpanded else { return }
                // Keep open if cursor is still inside the expanded panel bounds (e.g. context menu)
                if self.panel.frame.contains(NSEvent.mouseLocation) {
                    return
                }
                self.collapseNow()
            }
        }
        collapseGraceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: work)
    }

    func expandNow() {
        expandIntentWork?.cancel()
        collapseGraceWork?.cancel()
        shrinkFrameWork?.cancel()
        guard settings.enableDynamicIsland else { return }

        if !isVisible {
            panel.orderFrontRegardless()
            isVisible = true
        }
        updatePanelFrame(animatedToLarge: true, forPulse: false)
        state.expand()
        startOutsideClickMonitor()
        manager.refresh()
    }

    func collapseNow() {
        expandIntentWork?.cancel()
        collapseGraceWork?.cancel()
        stopOutsideClickMonitor()
        guard state.isExpanded else { return }
        state.collapse()
        scheduleFrameShrink()
    }

    private func scheduleFrameShrink() {
        shrinkFrameWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, !self.state.isExpanded, self.state.pulseEvent == nil else { return }
                self.updatePanelFrame(animatedToLarge: false, forPulse: false)
            }
        }
        shrinkFrameWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: work)
    }

    private func updatePanelFrame(animatedToLarge: Bool, forPulse: Bool) {
        let targetFrame: NSRect
        if animatedToLarge || state.isExpanded {
            targetFrame = Self.expandedFrame(for: state.metrics)
        } else if forPulse || state.pulseEvent != nil {
            targetFrame = Self.pulseFrame(for: state.metrics)
        } else {
            targetFrame = Self.collapsedFrame(for: state.metrics)
        }
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state.isExpanded else { return }
                if !self.panel.frame.contains(NSEvent.mouseLocation) {
                    self.collapseNow()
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

    private static func collapsedFrame(for metrics: NotchMetrics) -> NSRect {
        let width = metrics.collapsedWidth + metrics.topEarRadius * 2 + 4
        let height = metrics.collapsedHeight + metrics.topOffset
        return NSRect(
            x: round(metrics.screenFrame.midX - width / 2.0),
            y: round(metrics.screenFrame.maxY - height),
            width: round(width),
            height: round(height)
        )
    }

    private static func pulseFrame(for metrics: NotchMetrics) -> NSRect {
        let ear: CGFloat = metrics.hasNotch ? 12 : 0
        let width = metrics.pulseWidth + ear * 2 + 8
        let height = metrics.pulseHeight + metrics.topOffset + 10
        return NSRect(
            x: round(metrics.screenFrame.midX - width / 2.0),
            y: round(metrics.screenFrame.maxY - height),
            width: round(width),
            height: round(height)
        )
    }

    private static func expandedFrame(for metrics: NotchMetrics) -> NSRect {
        let width = metrics.expandedWidth + metrics.expandedEarRadius * 2 + 32
        let height = metrics.expandedMaxHeight
        return NSRect(
            x: round(metrics.screenFrame.midX - width / 2.0),
            y: round(metrics.screenFrame.maxY - height),
            width: round(width),
            height: round(height)
        )
    }
}

private final class NotchTrackingContainerView<Content: View>: NSView {
    private let hostingView: NSHostingView<Content>
    private let onMouseEntered: () -> Void
    private let onMouseExited: () -> Void
    private var trackingArea: NSTrackingArea?

    init(
        rootView: Content,
        onMouseEntered: @escaping () -> Void,
        onMouseExited: @escaping () -> Void
    ) {
        self.hostingView = NSHostingView(rootView: rootView)
        self.onMouseEntered = onMouseEntered
        self.onMouseExited = onMouseExited
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        hostingView.translatesAutoresizingMaskIntoConstraints = false
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onMouseEntered()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onMouseExited()
    }
}
