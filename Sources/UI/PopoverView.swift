import SwiftUI

struct PopoverView: View {
    @ObservedObject var manager: DeviceManager
    @ObservedObject var settings: AppSettings

    var onRefresh: () -> Void
    var onRequestPermission: () -> Void
    var onOpenSettings: (SettingsTab) -> Void
    var onQuit: () -> Void

    private var visibleDevices: [DetectedPeripheral] {
        if settings.showUnsupportedReceivers {
            return manager.devices
        }
        return manager.devices.filter(\.supportsBatteryTelemetry)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            if manager.needsInputMonitoringPermission {
                permissionBanner
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            Divider()
                .padding(.horizontal, 12)

            if visibleDevices.isEmpty {
                emptyState
                    .padding(.horizontal, 16)
                    .padding(.vertical, 22)
            } else {
                VStack(spacing: 2) {
                    ForEach(visibleDevices) { device in
                        DeviceBatteryRow(
                            device: device,
                            name: settings.displayName(for: device, state: manager.states[device.id]),
                            state: manager.states[device.id],
                            isPinned: settings.preferredDeviceID == device.id,
                            threshold: settings.lowBatteryThreshold,
                            onPinToggle: {
                                settings.preferredDeviceID = (settings.preferredDeviceID == device.id) ? "" : device.id
                            },
                            onRename: {
                                onOpenSettings(.devices)
                            },
                            onRefresh: onRefresh
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }

            Divider()
                .padding(.horizontal, 12)

            VStack(spacing: 2) {
                PopoverActionRow(title: "Ajustes…", shortcut: "⌘,", action: { onOpenSettings(.general) })
                PopoverActionRow(title: "Encerrar BatteryBar", shortcut: "⌘Q", action: onQuit)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .frame(width: 304)
    }

    private var header: some View {
        HStack {
            Text("Bateria")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(.quaternary.opacity(0.6)))
            }
            .buttonStyle(.plain)
            .disabled(manager.isRefreshing)
            .opacity(manager.isRefreshing ? 0.5 : 1.0)
            .help("Atualizar leituras agora (⌘R)")
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.orange)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Permissão necessária para 2.4 GHz")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Ative o BatteryBar em Ajustes > Privacidade e Segurança > Monitoramento de Entrada.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer()
                Button("Permitir acesso", action: onRequestPermission)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "computermouse")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Nenhum periférico sem fio detectado")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text("Conecte um receptor USB 2.4 GHz ou periférico Bluetooth para ver a bateria.")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct DeviceBatteryRow: View {
    let device: DetectedPeripheral
    let name: String
    let state: PeripheralState?
    let isPinned: Bool
    let threshold: Int
    let onPinToggle: () -> Void
    let onRename: () -> Void
    let onRefresh: () -> Void

    @StateObject private var hoverState = HoverState()

    private var percent: Int? { state?.percent }
    private var charging: Bool { state?.charging == true }

    private var tint: Color {
        guard device.supportsBatteryTelemetry, let percent else { return .secondary }
        if charging { return .green }
        if percent <= 10 { return .red }
        if percent <= threshold { return .orange }
        return .green
    }

    private var subtitle: String {
        if !device.supportsBatteryTelemetry {
            return device.telemetryNote ?? "2.4 GHz · Sem telemetria"
        }
        if state?.permissionRequired == true {
            return "\(device.connection.label) · Permissão necessária"
        }
        guard let updated = state?.updatedAt, percent != nil else {
            return "\(device.connection.label) · Aguardando leitura…"
        }
        if charging {
            return "\(device.connection.label) · Carregando"
        }
        let rel = Self.relativeTimeString(from: updated)
        if state?.isAsleep == true {
            return "Em repouso · \(rel)"
        }
        return "\(device.connection.label) · \(rel)"
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(.quaternary)
                    .frame(width: 32, height: 32)
                    .overlay {
                        Image(systemName: device.kind.symbol)
                            .font(.system(size: device.kind == .keyboard ? 13 : 14.5, weight: .medium))
                            .foregroundStyle(device.supportsBatteryTelemetry ? .primary : .secondary)
                    }

                if charging {
                    Circle()
                        .fill(.background)
                        .frame(width: 13, height: 13)
                        .overlay {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.green)
                        }
                        .offset(x: 2, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(device.supportsBatteryTelemetry ? .primary : .secondary)
                        .lineLimit(1)

                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Text(percent.map { "\($0)%" } ?? "--")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(percent != nil ? .primary : .secondary)
                }

                if device.supportsBatteryTelemetry {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.quaternary)
                            if let percent {
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(4, geo.size.width * CGFloat(percent) / 100.0))
                            }
                        }
                    }
                    .frame(height: 4)
                }

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hoverState.isHovering ? Color.primary.opacity(0.07) : .clear)
        )
        .contentShape(Rectangle())
        .onHover { hoverState.isHovering = $0 }
        .contextMenu {
            if device.supportsBatteryTelemetry {
                Button(isPinned ? "Desafixar da barra de menus" : "Fixar na barra de menus", action: onPinToggle)
            }
            Button("Renomear…", action: onRename)
            Divider()
            Button("Atualizar agora", action: onRefresh)
        }
    }

    private static func relativeTimeString(from date: Date) -> String {
        let elapsed = Date().timeIntervalSince(date)
        if elapsed < 45 {
            return "Agora"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

private struct PopoverActionRow: View {
    let title: String
    let shortcut: String
    let action: () -> Void

    @StateObject private var hoverState = HoverState()

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                Spacer()
                Text(shortcut)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hoverState.isHovering ? Color.primary.opacity(0.08) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoverState.isHovering = $0 }
    }
}

private final class HoverState: ObservableObject {
    @Published var isHovering = false
}
