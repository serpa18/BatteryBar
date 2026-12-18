import SwiftUI

enum SettingsTab: Hashable {
    case general
    case devices
}

@MainActor
private final class LoginItemModel: ObservableObject {
    @Published var launchAtLogin = LoginItemService.isEnabled
    @Published var loginError: String?

    func refresh() {
        launchAtLogin = LoginItemService.isEnabled
    }

    func toggle(_ newValue: Bool) {
        if let error = LoginItemService.setEnabled(newValue) {
            loginError = "Mova o BatteryBar.app para a pasta Aplicativos para ativar o início automático (\(error.localizedDescription))."
            launchAtLogin = LoginItemService.isEnabled
        } else {
            loginError = nil
            launchAtLogin = newValue
        }
    }
}

struct SettingsView: View {
    @ObservedObject var manager: DeviceManager
    @ObservedObject var settings: AppSettings
    @Binding var selectedTab: SettingsTab

    @StateObject private var loginModel = LoginItemModel()

    var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tabItem {
                    Label("Geral", systemImage: "gearshape")
                }
                .tag(SettingsTab.general)

            devicesTab
                .tabItem {
                    Label("Dispositivos", systemImage: "computermouse")
                }
                .tag(SettingsTab.devices)
        }
        .frame(width: 480, height: 575)
    }

    private var generalTab: some View {
        Form {
            Section("Ilha Dinâmica") {
                Toggle("Ativar Ilha Dinâmica na câmera", isOn: $settings.enableDynamicIsland)

                if settings.enableDynamicIsland {
                    Picker("Tela", selection: $settings.notchScreenPreference) {
                        Text("Automático (Notch do MacBook)").tag(NotchScreenResolver.autoPreference)
                        Text("Tela principal").tag(NotchScreenResolver.mainPreference)
                        ForEach(NSScreen.screens, id: \.localizedName) { screen in
                            Text(screen.localizedName).tag(screen.localizedName)
                        }
                    }

                    Toggle("Expandir ao passar o mouse", isOn: $settings.expandIslandOnHover)
                    Toggle("Pulsar ao carregar ou bateria baixa", isOn: $settings.enableLiveActivityPulse)
                    Toggle("Mostrar também na barra de menus", isOn: $settings.showMenuBarIcon)
                }
            }

            Section("Barra de Menus") {
                Picker("Exibição", selection: $settings.menuBarStyle) {
                    ForEach(MenuBarDisplayStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }

                Picker("Intervalo de atualização", selection: $settings.refreshIntervalSeconds) {
                    ForEach(AppSettings.refreshOptions, id: \.seconds) { option in
                        Text(option.title).tag(option.seconds)
                    }
                }
            }

            Section("Notificações e Inicialização") {
                Toggle("Notificar quando a bateria estiver baixa", isOn: $settings.notifyLowBattery)

                if settings.notifyLowBattery {
                    Picker("Avisar abaixo de", selection: $settings.lowBatteryThreshold) {
                        ForEach(AppSettings.thresholdOptions, id: \.self) { value in
                            Text("\(value)%").tag(value)
                        }
                    }
                }

                Toggle("Abrir automaticamente ao iniciar sessão", isOn: Binding(
                    get: { loginModel.launchAtLogin },
                    set: { loginModel.toggle($0) }
                ))

                if let loginError = loginModel.loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            loginModel.refresh()
        }
    }

    private var devicesTab: some View {
        Form {
            Section("Barra de Menus") {
                Picker("Dispositivo principal", selection: $settings.preferredDeviceID) {
                    Text("Automático (menor bateria)").tag("")
                    ForEach(manager.devices.filter(\.supportsBatteryTelemetry)) { device in
                        Text(settings.displayName(for: device, state: manager.states[device.id]))
                            .tag(device.id)
                    }
                }

                Toggle("Mostrar receptores 2.4 GHz sem telemetria", isOn: $settings.showUnsupportedReceivers)
            }

            Section("Periféricos Conectados") {
                if manager.devices.isEmpty {
                    Text("Nenhum periférico detectado no momento.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(manager.devices) { device in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: device.kind.symbol)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18)

                                TextField(
                                    device.defaultName,
                                    text: Binding(
                                        get: { settings.customNames[device.vidPidKey] ?? device.defaultName },
                                        set: { newVal in
                                            if newVal == device.defaultName {
                                                settings.setCustomName("", for: device.vidPidKey)
                                            } else {
                                                settings.setCustomName(newVal, for: device.vidPidKey)
                                            }
                                        }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)
                            }

                            HStack(spacing: 8) {
                                Text("\(device.connection.label) · \(device.vidPidDisplay)")
                                if let pct = manager.states[device.id]?.percent {
                                    Text("· \(pct)%")
                                } else if !device.supportsBatteryTelemetry {
                                    Text("· Sem telemetria via 2.4 GHz")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 26)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
