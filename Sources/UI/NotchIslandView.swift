import SwiftUI

struct NotchIslandView: View {
    @ObservedObject var state: NotchIslandState
    @ObservedObject var manager: DeviceManager
    @ObservedObject var settings: AppSettings

    var onExpandTap: () -> Void
    var onCollapseTap: () -> Void
    var onRefresh: () -> Void
    var onRequestPermission: () -> Void
    var onOpenSettings: (SettingsTab) -> Void
    var onQuit: () -> Void

    private var metrics: NotchMetrics { state.metrics }

    private var visibleDevices: [DetectedPeripheral] {
        if settings.showUnsupportedReceivers {
            return manager.devices
        }
        return manager.devices.filter(\.supportsBatteryTelemetry)
    }

    private var readableDevices: [DetectedPeripheral] {
        manager.devices.filter { manager.states[$0.id]?.percent != nil }
    }

    private var primaryDevice: DetectedPeripheral? {
        manager.primaryDevice(preferredID: settings.preferredDeviceID)
    }

    private var earRadius: CGFloat {
        if state.isExpanded { return metrics.expandedEarRadius }
        if state.pulseEvent != nil { return metrics.hasNotch ? 12 : 0 }
        return metrics.topEarRadius
    }

    private var bottomRadius: CGFloat {
        if state.isExpanded { return 24 }
        if state.pulseEvent != nil { return metrics.hasNotch ? 16 : 17 }
        return metrics.hasNotch ? 12 : 15
    }

    private var bodyWidth: CGFloat {
        if state.isExpanded { return metrics.expandedWidth }
        if state.pulseEvent != nil { return metrics.pulseWidth }
        return metrics.collapsedWidth
    }

    private var totalWidth: CGFloat {
        bodyWidth + (metrics.hasNotch ? earRadius * 2 : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            islandContent
                .padding(.horizontal, metrics.hasNotch ? earRadius : 0)
                .frame(width: totalWidth)
                .frame(minHeight: state.isExpanded ? nil : (state.pulseEvent != nil ? metrics.pulseHeight : metrics.collapsedHeight))
                .background {
                    NotchShape(
                        topEarRadius: earRadius,
                        bottomCornerRadius: bottomRadius,
                        isAttachedToTop: metrics.hasNotch
                    )
                    .fill(Color.black)
                    .overlay {
                        NotchShape(
                            topEarRadius: earRadius,
                            bottomCornerRadius: bottomRadius,
                            isAttachedToTop: metrics.hasNotch
                        )
                        .stroke(
                            Color.white.opacity(state.isExpanded ? 0.13 : 0.08),
                            lineWidth: 0.75
                        )
                    }
                    .shadow(
                        color: Color.black.opacity(state.isExpanded ? 0.50 : (metrics.hasNotch ? 0.25 : 0.35)),
                        radius: state.isExpanded ? 18 : 8,
                        x: 0,
                        y: state.isExpanded ? 9 : 4
                    )
                }
                .contentShape(
                    NotchShape(
                        topEarRadius: earRadius,
                        bottomCornerRadius: bottomRadius,
                        isAttachedToTop: metrics.hasNotch
                    )
                )
                .onTapGesture {
                    if !state.isExpanded {
                        onExpandTap()
                    }
                }
                .padding(.top, metrics.topOffset)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var islandContent: some View {
        if state.isExpanded {
            expandedContent
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else if let event = state.pulseEvent {
            pulseContent(event)
                .transition(.opacity)
        } else {
            compactContent
                .transition(.opacity)
        }
    }

    // MARK: - Compact Mode

    @ViewBuilder
    private var compactContent: some View {
        if metrics.hasNotch {
            let wingWidth = max(48, (metrics.collapsedWidth - metrics.notchWidth) / 2)
            HStack(spacing: 0) {
                compactLeftWing
                    .frame(width: wingWidth, height: metrics.collapsedHeight)

                Spacer()
                    .frame(width: metrics.notchWidth)

                compactRightWing
                    .frame(width: wingWidth, height: metrics.collapsedHeight)
            }
        } else {
            compactFloatingPill
                .padding(.horizontal, 12)
                .frame(height: metrics.collapsedHeight)
        }
    }

    @ViewBuilder
    private var compactLeftWing: some View {
        if readableDevices.count >= 2 {
            let first = readableDevices[0]
            let firstState = manager.states[first.id]
            compactMiniBadge(device: first, state: firstState)
        } else if let primary = primaryDevice, let st = manager.states[primary.id], st.percent != nil {
            HStack(spacing: 4) {
                Image(systemName: primary.kind.symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(batteryTint(percent: st.percent, charging: st.charging == true))
                if st.charging == true {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.green)
                }
            }
            .padding(.leading, 4)
        } else if manager.needsInputMonitoringPermission {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
        } else {
            Image(systemName: primaryDevice?.kind.symbol ?? "computermouse.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.65))
        }
    }

    @ViewBuilder
    private var compactRightWing: some View {
        if readableDevices.count >= 2 {
            let second = readableDevices[1]
            let secondState = manager.states[second.id]
            compactMiniBadge(device: second, state: secondState)
        } else if let primary = primaryDevice, let st = manager.states[primary.id], let pct = st.percent {
            HStack(spacing: 5) {
                Text("\(pct)%")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                MiniRingGauge(
                    percent: pct,
                    tint: batteryTint(percent: pct, charging: st.charging == true),
                    size: 13
                )
            }
            .padding(.trailing, 4)
        } else if manager.needsInputMonitoringPermission {
            Text("Liberar")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.orange)
        } else {
            Text("--%")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.55))
        }
    }

    private func compactMiniBadge(device: DetectedPeripheral, state: PeripheralState?) -> some View {
        let pct = state?.percent ?? 0
        let charging = state?.charging == true
        let tint = batteryTint(percent: state?.percent, charging: charging)
        return HStack(spacing: 3.5) {
            Image(systemName: device.kind.symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text("\(pct)%")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.green)
            }
        }
    }

    @ViewBuilder
    private var compactFloatingPill: some View {
        if readableDevices.count >= 2 {
            HStack(spacing: 10) {
                compactMiniBadge(device: readableDevices[0], state: manager.states[readableDevices[0].id])
                Rectangle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 1, height: 12)
                compactMiniBadge(device: readableDevices[1], state: manager.states[readableDevices[1].id])
            }
        } else if let primary = primaryDevice, let st = manager.states[primary.id], let pct = st.percent {
            let tint = batteryTint(percent: pct, charging: st.charging == true)
            HStack(spacing: 6) {
                Image(systemName: primary.kind.symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                MiniRingGauge(percent: pct, tint: tint, size: 13)
                Text("\(pct)%")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        } else if manager.needsInputMonitoringPermission {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("Permissão 2.4 GHz")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "computermouse.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.65))
                Text("BatteryBar")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
        }
    }

    // MARK: - Pulse Mode

    @ViewBuilder
    private func pulseContent(_ event: IslandPulseEvent) -> some View {
        if metrics.hasNotch {
            let wingWidth = max(84, (metrics.pulseWidth - metrics.notchWidth) / 2)
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: event.icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(event.tint)
                    Text(event.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .frame(width: wingWidth, height: metrics.pulseHeight)

                Spacer()
                    .frame(width: metrics.notchWidth)

                Text(event.detail)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(event.tint)
                    .lineLimit(1)
                    .frame(width: wingWidth, height: metrics.pulseHeight)
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: event.icon)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(event.tint)
                Text(event.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(event.detail)
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(event.tint)
            }
            .padding(.horizontal, 14)
            .frame(height: metrics.pulseHeight)
        }
    }

    // MARK: - Expanded Mode

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            expandedHeader

            if manager.needsInputMonitoringPermission {
                permissionCallout
            }

            if visibleDevices.isEmpty {
                expandedEmptyState
            } else {
                VStack(spacing: 8) {
                    ForEach(visibleDevices) { device in
                        IslandDeviceCard(
                            device: device,
                            name: settings.displayName(for: device, state: manager.states[device.id]),
                            state: manager.states[device.id],
                            isPinned: settings.preferredDeviceID == device.id,
                            threshold: settings.lowBatteryThreshold,
                            onPinToggle: {
                                settings.preferredDeviceID = (settings.preferredDeviceID == device.id) ? "" : device.id
                            },
                            onRename: {
                                onCollapseTap()
                                onOpenSettings(.devices)
                            },
                            onRefresh: onRefresh
                        )
                    }
                }
            }

            expandedFooter
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .padding(.top, metrics.hasNotch ? 0 : 10)
    }

    @ViewBuilder
    private var expandedHeader: some View {
        if metrics.hasNotch {
            let sideWidth = max(72, (metrics.expandedWidth - 28 - metrics.notchWidth) / 2)
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(manager.isRefreshing ? Color.yellow : Color.green)
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: (manager.isRefreshing ? Color.yellow : Color.green).opacity(0.8), radius: 4)
                    Text("BatteryBar")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.88))
                }
                .frame(width: sideWidth, height: max(metrics.notchHeight, 32), alignment: .leading)

                Spacer()
                    .frame(width: metrics.notchWidth)

                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    IslandIconButton(systemName: "arrow.clockwise", help: "Atualizar agora", disabled: manager.isRefreshing, action: onRefresh)
                    IslandIconButton(systemName: "gearshape.fill", help: "Ajustes", disabled: false) {
                        onCollapseTap()
                        onOpenSettings(.general)
                    }
                }
                .frame(width: sideWidth, height: max(metrics.notchHeight, 32), alignment: .trailing)
            }
        } else {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(manager.isRefreshing ? Color.yellow : Color.green)
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: (manager.isRefreshing ? Color.yellow : Color.green).opacity(0.8), radius: 4)
                    Text("BatteryBar")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.9))
                }

                Spacer()

                HStack(spacing: 6) {
                    IslandIconButton(systemName: "arrow.clockwise", help: "Atualizar agora", disabled: manager.isRefreshing, action: onRefresh)
                    IslandIconButton(systemName: "gearshape.fill", help: "Ajustes", disabled: false) {
                        onCollapseTap()
                        onOpenSettings(.general)
                    }
                }
            }
        }
    }

    private var permissionCallout: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Permissão necessária para 2.4 GHz")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Ative em Privacidade > Monitoramento de Entrada.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.68))
            }

            Spacer(minLength: 4)

            Button("Liberar") {
                onCollapseTap()
                onRequestPermission()
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.orange))
            .foregroundStyle(.black)
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.orange.opacity(0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.75)
                )
        )
    }

    private var expandedEmptyState: some View {
        HStack(spacing: 12) {
            Image(systemName: "computermouse")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(Color.white.opacity(0.45))
            VStack(alignment: .leading, spacing: 2) {
                Text("Nenhum periférico sem fio conectado")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text("Conecte um receptor 2.4 GHz ou periférico Bluetooth.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private var expandedFooter: some View {
        HStack(spacing: 8) {
            IslandPillButton(title: "Atualizar", icon: "arrow.clockwise", action: onRefresh)
            IslandPillButton(title: "Ajustes", icon: "slider.horizontal.3") {
                onCollapseTap()
                onOpenSettings(.general)
            }
            Spacer()
            IslandPillButton(title: "Encerrar", icon: "power", destructive: true, action: onQuit)
        }
        .padding(.top, 2)
    }

    private func batteryTint(percent: Int?, charging: Bool) -> Color {
        guard let percent else { return Color.white.opacity(0.45) }
        if charging { return .green }
        if percent <= 10 { return .red }
        if percent <= settings.lowBatteryThreshold { return .orange }
        return .green
    }
}

private struct MiniRingGauge: View {
    let percent: Int
    let tint: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 2)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

private struct IslandDeviceCard: View {
    let device: DetectedPeripheral
    let name: String
    let state: PeripheralState?
    let isPinned: Bool
    let threshold: Int
    let onPinToggle: () -> Void
    let onRename: () -> Void
    let onRefresh: () -> Void

    @StateObject private var hoverState = IslandHoverModel()

    private var percent: Int? { state?.percent }
    private var charging: Bool { state?.charging == true }

    private var tint: Color {
        guard device.supportsBatteryTelemetry, let percent else { return Color.white.opacity(0.35) }
        if charging { return .green }
        if percent <= 10 { return .red }
        if percent <= threshold { return .orange }
        return .green
    }

    private var gradientColors: [Color] {
        guard device.supportsBatteryTelemetry, let percent else {
            return [Color.white.opacity(0.3), Color.white.opacity(0.2)]
        }
        if charging { return [.green, .mint] }
        if percent <= 10 { return [.red, .pink] }
        if percent <= threshold { return [.orange, .yellow] }
        return [.green, .mint]
    }

    private var statusLine: String {
        if !device.supportsBatteryTelemetry {
            return device.telemetryNote ?? "Sem telemetria via 2.4 GHz"
        }
        if state?.permissionRequired == true {
            return "Permissão necessária"
        }
        guard let updated = state?.updatedAt, percent != nil else {
            return "Aguardando leitura…"
        }
        if charging {
            return "Carregando"
        }
        let elapsed = Date().timeIntervalSince(updated)
        let when: String
        if elapsed < 45 {
            when = "Agora"
        } else {
            let f = RelativeDateTimeFormatter()
            f.locale = Locale(identifier: "pt_BR")
            f.unitsStyle = .short
            when = f.localizedString(for: updated, relativeTo: Date())
        }
        return state?.isAsleep == true ? "Em repouso · \(when)" : when
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if device.supportsBatteryTelemetry, percent != nil {
                    Circle()
                        .fill(tint.opacity(0.18))
                        .frame(width: 52, height: 52)
                        .blur(radius: 6)
                }

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.13), lineWidth: 4.5)
                    if device.supportsBatteryTelemetry, let percent {
                        Circle()
                            .trim(from: 0, to: CGFloat(percent) / 100.0)
                            .stroke(
                                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: percent)
                    }
                    Image(systemName: device.kind.symbol)
                        .font(.system(size: device.kind == .keyboard ? 14 : 16, weight: .semibold))
                        .foregroundStyle(device.supportsBatteryTelemetry ? .white : Color.white.opacity(0.45))
                }
                .frame(width: 44, height: 44)

                if charging {
                    Circle()
                        .fill(Color.black)
                        .frame(width: 16, height: 16)
                        .overlay {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.green)
                        }
                        .offset(x: 2, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(device.supportsBatteryTelemetry ? .white : Color.white.opacity(0.65))
                        .lineLimit(1)

                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.green)
                    }
                }

                HStack(spacing: 6) {
                    Text(device.connection.label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.11)))

                    Text(statusLine)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)

                    if let mv = state?.voltageMV {
                        Text(String(format: "%.2fV", Double(mv) / 1000.0))
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                Text(percent.map { "\($0)%" } ?? "--")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(percent != nil ? .white : Color.white.opacity(0.45))

                if device.supportsBatteryTelemetry {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                        if let percent {
                            Capsule()
                                .fill(LinearGradient(colors: gradientColors, startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(4, 44 * CGFloat(percent) / 100.0))
                        }
                    }
                    .frame(width: 44, height: 4)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(hoverState.isHovering ? 0.11 : 0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )
        )
        .contentShape(Rectangle())
        .onHover { hoverState.isHovering = $0 }
        .contextMenu {
            if device.supportsBatteryTelemetry {
                Button(isPinned ? "Desafixar da ilha" : "Fixar na ilha", action: onPinToggle)
            }
            Button("Renomear…", action: onRename)
            Divider()
            Button("Atualizar agora", action: onRefresh)
        }
    }
}

private struct IslandIconButton: View {
    let systemName: String
    let help: String
    let disabled: Bool
    let action: () -> Void

    @StateObject private var hoverState = IslandHoverModel()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(disabled ? 0.35 : 0.88))
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(Color.white.opacity(hoverState.isHovering ? 0.22 : 0.12))
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
        .onHover { hoverState.isHovering = $0 }
    }
}

private struct IslandPillButton: View {
    let title: String
    let icon: String
    var destructive: Bool = false
    let action: () -> Void

    @StateObject private var hoverState = IslandHoverModel()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(destructive ? Color.red.opacity(0.92) : Color.white.opacity(0.86))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(
                        destructive
                            ? Color.red.opacity(hoverState.isHovering ? 0.24 : 0.14)
                            : Color.white.opacity(hoverState.isHovering ? 0.16 : 0.09)
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hoverState.isHovering = $0 }
    }
}

private final class IslandHoverModel: ObservableObject {
    @Published var isHovering = false
}
