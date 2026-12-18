import AppKit
import Combine
import SwiftUI

struct NotchMetrics: Equatable {
    let screenFrame: NSRect
    let hasNotch: Bool
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let topOffset: CGFloat
    let collapsedWidth: CGFloat
    let collapsedHeight: CGFloat
    let expandedWidth: CGFloat = 396
    let expandedMaxHeight: CGFloat = 320
    let pulseWidth: CGFloat
    let pulseHeight: CGFloat

    var topEarRadius: CGFloat { hasNotch ? 10 : 0 }
    var expandedEarRadius: CGFloat { hasNotch ? 16 : 0 }

    static func from(screen: NSScreen?) -> NotchMetrics {
        guard let screen else {
            return NotchMetrics(
                screenFrame: NSRect(x: 0, y: 0, width: 1440, height: 900),
                hasNotch: false,
                notchWidth: 0,
                notchHeight: 0,
                topOffset: 6,
                collapsedWidth: 172,
                collapsedHeight: 30,
                pulseWidth: 280,
                pulseHeight: 34
            )
        }

        let topInset = screen.safeAreaInsets.top
        let auxLeft = screen.auxiliaryTopLeftArea
        let auxRight = screen.auxiliaryTopRightArea
        let hasNotch = topInset > 0 && auxLeft != nil && auxRight != nil

        let rawNotchWidth: CGFloat
        if hasNotch, let left = auxLeft, let right = auxRight {
            rawNotchWidth = max(160, min(260, right.minX - left.maxX))
        } else {
            rawNotchWidth = 0
        }

        let notchHeight = hasNotch ? topInset : 0
        let collapsedWidth = hasNotch ? rawNotchWidth + 144 : 172
        let collapsedHeight = hasNotch ? max(notchHeight, 32) : 30
        let pulseWidth = hasNotch ? rawNotchWidth + 244 : 296
        let pulseHeight = hasNotch ? max(notchHeight, 34) : 34

        return NotchMetrics(
            screenFrame: screen.frame,
            hasNotch: hasNotch,
            notchWidth: rawNotchWidth,
            notchHeight: notchHeight,
            topOffset: hasNotch ? 0 : 6,
            collapsedWidth: collapsedWidth,
            collapsedHeight: collapsedHeight,
            pulseWidth: pulseWidth,
            pulseHeight: pulseHeight
        )
    }
}

enum NotchScreenResolver {
    static let autoPreference = ""
    static let mainPreference = "__main__"

    static func resolve(preference: String) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        if preference == mainPreference {
            return NSScreen.main ?? screens.first
        }

        if preference != autoPreference {
            if let named = screens.first(where: { $0.localizedName == preference }) {
                return named
            }
        }

        if let notchScreen = screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notchScreen
        }
        return NSScreen.main ?? screens.first
    }
}

struct IslandPulseEvent: Equatable {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
}

@MainActor
final class NotchIslandState: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isHovered: Bool = false
    @Published var pulseEvent: IslandPulseEvent? = nil
    @Published var metrics: NotchMetrics

    private var pulseWorkItem: DispatchWorkItem?

    init(metrics: NotchMetrics) {
        self.metrics = metrics
    }

    func expand() {
        guard !isExpanded else { return }
        pulseWorkItem?.cancel()
        pulseWorkItem = nil
        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            pulseEvent = nil
            isExpanded = true
        }
    }

    func collapse() {
        guard isExpanded else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isExpanded = false
        }
    }

    func toggle() {
        if isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    func showPulse(_ event: IslandPulseEvent, duration: TimeInterval = 3.5) {
        guard !isExpanded else { return }
        pulseWorkItem?.cancel()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            pulseEvent = event
        }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                    self?.pulseEvent = nil
                }
            }
        }
        pulseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
