import AppKit
import SwiftUI

@MainActor
enum StatusBarRenderer {
    static func render(
        button: NSStatusBarButton,
        devices: [DetectedPeripheral],
        states: [String: PeripheralState],
        preferredDeviceID: String,
        style: MenuBarDisplayStyle,
        threshold: Int,
        primaryDevice: DetectedPeripheral?
    ) {
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)

        switch style {
        case .allDevices:
            let readable = devices.filter { states[$0.id]?.percent != nil }
            if readable.isEmpty {
                applySingle(button: button, device: primaryDevice, state: primaryDevice.flatMap { states[$0.id] }, style: .batteryWithPercent, threshold: threshold)
            } else {
                button.image = nil
                button.attributedTitle = combinedAttributedTitle(devices: readable, states: states, threshold: threshold)
                button.toolTip = readable.map { device in
                    let pct = states[device.id]?.percent.map { "\($0)%" } ?? "--"
                    return "\(device.defaultName): \(pct)"
                }.joined(separator: "\n")
            }

        case .batteryWithPercent, .deviceIconWithPercent, .iconOnly:
            let state = primaryDevice.flatMap { states[$0.id] }
            applySingle(button: button, device: primaryDevice, state: state, style: style, threshold: threshold)
        }
    }

    private static func applySingle(
        button: NSStatusBarButton,
        device: DetectedPeripheral?,
        state: PeripheralState?,
        style: MenuBarDisplayStyle,
        threshold: Int
    ) {
        let percent = state?.percent
        let charging = state?.charging ?? false

        switch style {
        case .batteryWithPercent, .allDevices:
            button.image = batteryIcon(percent: percent, charging: charging, threshold: threshold)
            button.title = percent.map { " \($0)%" } ?? " --"
            button.imagePosition = .imageLeading

        case .deviceIconWithPercent:
            let symbolName = device?.kind.symbol ?? "battery.100"
            if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: device?.defaultName) {
                let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
                let configured = img.withSymbolConfiguration(config) ?? img
                configured.isTemplate = true
                button.image = configured
            }
            button.title = percent.map { " \($0)%" } ?? " --"
            button.imagePosition = .imageLeading

        case .iconOnly:
            button.image = batteryIcon(percent: percent, charging: charging, threshold: threshold)
            button.title = ""
            button.imagePosition = .imageOnly
        }

        if let device {
            let pctText = percent.map { "\($0)%" } ?? "--"
            let extra = charging ? " (Carregando)" : ""
            button.toolTip = "\(device.defaultName): \(pctText)\(extra)"
        } else {
            button.toolTip = "BatteryBar"
        }
    }

    private static func combinedAttributedTitle(
        devices: [DetectedPeripheral],
        states: [String: PeripheralState],
        threshold: Int
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

        for (index, device) in devices.enumerated() {
            if index > 0 {
                result.append(NSAttributedString(string: "  ", attributes: [.font: font]))
            }

            if let symbol = NSImage(systemSymbolName: device.kind.symbol, accessibilityDescription: device.defaultName) {
                let config = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
                let img = symbol.withSymbolConfiguration(config) ?? symbol
                img.isTemplate = true
                let attachment = NSTextAttachment()
                attachment.image = img
                attachment.bounds = CGRect(x: 0, y: -1.5, width: img.size.width, height: img.size.height)
                result.append(NSAttributedString(attachment: attachment))
                result.append(NSAttributedString(string: " ", attributes: [.font: font]))
            }

            let state = states[device.id]
            let pct = state?.percent ?? 0
            let color: NSColor
            if state?.charging == true {
                color = .systemGreen
            } else if pct <= 10 {
                color = .systemRed
            } else if pct <= threshold {
                color = .systemOrange
            } else {
                color = .labelColor
            }

            result.append(NSAttributedString(
                string: "\(pct)%",
                attributes: [.font: font, .foregroundColor: color]
            ))
        }
        return result
    }

    static func batteryIcon(percent: Int?, charging: Bool, threshold: Int) -> NSImage {
        let size = NSSize(width: 24, height: 13)
        let isCritical = (percent ?? 100) <= 10 && !charging && percent != nil
        let isLow = (percent ?? 100) <= threshold && !charging && percent != nil
        let useTemplate = !isCritical && !isLow && !charging

        let image = NSImage(size: size, flipped: false) { _ in
            let bodyRect = NSRect(x: 1, y: 1.5, width: 19.5, height: 10)
            let outlinePath = NSBezierPath(roundedRect: bodyRect, xRadius: 2.8, yRadius: 2.8)
            outlinePath.lineWidth = 1.15

            let strokeColor: NSColor = useTemplate ? .black : .labelColor
            strokeColor.withAlphaComponent(0.85).setStroke()
            outlinePath.stroke()

            // Positive battery terminal nub
            let nubRect = NSRect(x: bodyRect.maxX + 0.9, y: bodyRect.midY - 2.1, width: 1.6, height: 4.2)
            let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.8, yRadius: 0.8)
            strokeColor.withAlphaComponent(0.75).setFill()
            nubPath.fill()

            if let percent {
                let innerMaxWidth = bodyRect.width - 3.6
                let clamped = max(0, min(100, percent))
                let fillWidth = max(clamped > 0 ? 2.0 : 0.0, innerMaxWidth * CGFloat(clamped) / 100.0)
                if fillWidth > 0 {
                    let fillRect = NSRect(
                        x: bodyRect.minX + 1.8,
                        y: bodyRect.minY + 1.8,
                        width: fillWidth,
                        height: bodyRect.height - 3.6
                    )
                    let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.2, yRadius: 1.2)
                    let fillColor: NSColor
                    if charging {
                        fillColor = .systemGreen
                    } else if isCritical {
                        fillColor = .systemRed
                    } else if isLow {
                        fillColor = .systemOrange
                    } else {
                        fillColor = strokeColor
                    }
                    fillColor.setFill()
                    fillPath.fill()
                }
            }

            if charging {
                // Crisp subtle lightning bolt indicator centered over the battery body
                let bolt = NSBezierPath()
                let cx = bodyRect.midX
                let cy = bodyRect.midY
                bolt.move(to: NSPoint(x: cx + 1.2, y: cy + 3.6))
                bolt.line(to: NSPoint(x: cx - 2.0, y: cy - 0.3))
                bolt.line(to: NSPoint(x: cx + 0.1, y: cy - 0.3))
                bolt.line(to: NSPoint(x: cx - 1.2, y: cy - 3.6))
                bolt.line(to: NSPoint(x: cx + 2.0, y: cy + 0.3))
                bolt.line(to: NSPoint(x: cx - 0.1, y: cy + 0.3))
                bolt.close()
                NSColor.white.setFill()
                bolt.fill()
            }

            return true
        }
        image.isTemplate = useTemplate
        return image
    }
}
