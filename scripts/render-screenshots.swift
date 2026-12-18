import AppKit
import SwiftUI

@main
enum RenderScreenshotsMain {
    @MainActor
    static func main() {
        let outDir: URL
        if CommandLine.arguments.count >= 2 {
            outDir = URL(fileURLWithPath: CommandLine.arguments[1])
        } else {
            outDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("build/screenshots")
        }

        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .darkAqua)

        let (manager, settings) = makePreviewEnvironment()

        renderDynamicIslandExpanded(manager: manager, settings: settings, to: outDir.appendingPathComponent("dynamic-island-expanded.png"))
        renderDynamicIslandCompact(manager: manager, settings: settings, to: outDir.appendingPathComponent("dynamic-island-compact.png"))
        renderMenuBarPopover(manager: manager, settings: settings, to: outDir.appendingPathComponent("menubar-popover.png"))
        renderSettingsWindow(manager: manager, settings: settings, to: outDir.appendingPathComponent("settings.png"))

        print("Rendered 4 screenshots to \(outDir.path)")
    }

    @MainActor
    private static func makePreviewEnvironment() -> (DeviceManager, AppSettings) {
        let settings = AppSettings.shared
        settings.enableDynamicIsland = true
        settings.showUnsupportedReceivers = false
        settings.lowBatteryThreshold = 20
        settings.menuBarStyle = .batteryWithPercent
        settings.setCustomName("Redragon Mouse", for: "3554:f5d5")
        settings.setCustomName("Kumara Pro", for: "000e:3412")

        let mouseInfo = HIDDeviceInfo.preview(
            vendorID: 0x3554,
            productID: 0xF5D5,
            locationID: 0x01100000,
            usagePage: 0xFF02,
            usage: 0x0002,
            manufacturer: "CX",
            product: "2.4G Wireless Receiver",
            transport: "USB"
        )
        let mouseDriver = CompxDriver()
        let mouse = DetectedPeripheral(
            id: "3554:f5d5:01100000:compx-24g",
            vendorID: mouseInfo.vendorID,
            productID: mouseInfo.productID,
            locationID: mouseInfo.locationID,
            defaultName: "Redragon Wireless Mouse",
            brand: "Redragon",
            kind: .mouse,
            connection: .rf24,
            supportsBatteryTelemetry: true,
            telemetryNote: nil,
            info: mouseInfo,
            driver: mouseDriver
        )

        let kbInfo = HIDDeviceInfo.preview(
            vendorID: 0x000E,
            productID: 0x3412,
            locationID: 0xAEE07CDE,
            usagePage: 0x0001,
            usage: 0x0006,
            manufacturer: "BEKEN",
            product: "BT5.0 KB",
            transport: "Bluetooth Low Energy"
        )
        let kbDriver = NativeBluetoothDriver()
        let keyboard = DetectedPeripheral(
            id: "000e:3412:aee07cde:native-bluetooth",
            vendorID: kbInfo.vendorID,
            productID: kbInfo.productID,
            locationID: kbInfo.locationID,
            defaultName: "BT5.0 KB",
            brand: "BEKEN",
            kind: .keyboard,
            connection: .bluetooth,
            supportsBatteryTelemetry: true,
            telemetryNote: nil,
            info: kbInfo,
            driver: kbDriver
        )

        let now = Date()
        let states: [String: PeripheralState] = [
            mouse.id: PeripheralState(
                percent: 90,
                charging: false,
                voltageMV: 4060,
                resolvedModelName: nil,
                updatedAt: now,
                isAsleep: false,
                permissionRequired: false
            ),
            keyboard.id: PeripheralState(
                percent: 80,
                charging: false,
                voltageMV: nil,
                resolvedModelName: nil,
                updatedAt: now,
                isAsleep: false,
                permissionRequired: false
            ),
        ]

        let manager = DeviceManager()
        manager.loadPreviewData(devices: [mouse, keyboard], states: states)
        settings.preferredDeviceID = ""
        return (manager, settings)
    }

    private static var notchPreviewMetrics: NotchMetrics {
        NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
            hasNotch: true,
            notchWidth: 185,
            notchHeight: 32,
            topOffset: 0,
            collapsedWidth: 185 + 144,
            collapsedHeight: 32,
            pulseWidth: 185 + 244,
            pulseHeight: 34
        )
    }

    @MainActor
    private static func renderDynamicIslandExpanded(manager: DeviceManager, settings: AppSettings, to url: URL) {
        let state = NotchIslandState(metrics: notchPreviewMetrics)
        state.isExpanded = true

        let view = ZStack(alignment: .top) {
            MacOSWallpaperBackdrop()
            VStack(spacing: 0) {
                MacOSMenuBarStrip()
                Spacer()
            }
            NotchIslandView(
                state: state,
                manager: manager,
                settings: settings,
                onExpandTap: {},
                onCollapseTap: {},
                onRefresh: {},
                onRequestPermission: {},
                onOpenSettings: { _ in },
                onQuit: {}
            )
            MacBookCameraLensDot()
        }
        .frame(width: 760, height: 340)

        saveSwiftUIView(view, size: CGSize(width: 760, height: 340), to: url)
    }

    @MainActor
    private static func renderDynamicIslandCompact(manager: DeviceManager, settings: AppSettings, to url: URL) {
        let compactState = NotchIslandState(metrics: notchPreviewMetrics)

        let pulseState = NotchIslandState(metrics: notchPreviewMetrics)
        pulseState.pulseEvent = IslandPulseEvent(
            icon: "bolt.fill",
            tint: .green,
            title: "Redragon Mouse",
            detail: "92% Carregando"
        )

        let view = ZStack {
            MacOSWallpaperBackdrop()

            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("MODO COMPACTO")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.55))
                        .padding(.leading, 4)

                    ZStack(alignment: .top) {
                        MacOSMenuBarStrip()
                        NotchIslandView(
                            state: compactState,
                            manager: manager,
                            settings: settings,
                            onExpandTap: {},
                            onCollapseTap: {},
                            onRefresh: {},
                            onRequestPermission: {},
                            onOpenSettings: { _ in },
                            onQuit: {}
                        )
                        MacBookCameraLensDot()
                    }
                    .frame(height: 54, alignment: .top)
                    .background(Color.black.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("PULSO LIVE ACTIVITY")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.55))
                        .padding(.leading, 4)

                    ZStack(alignment: .top) {
                        MacOSMenuBarStrip()
                        NotchIslandView(
                            state: pulseState,
                            manager: manager,
                            settings: settings,
                            onExpandTap: {},
                            onCollapseTap: {},
                            onRefresh: {},
                            onRequestPermission: {},
                            onOpenSettings: { _ in },
                            onQuit: {}
                        )
                        MacBookCameraLensDot()
                    }
                    .frame(height: 56, alignment: .top)
                    .background(Color.black.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(width: 760, height: 210)

        saveSwiftUIView(view, size: CGSize(width: 760, height: 210), to: url)
    }

    @MainActor
    private static func renderMenuBarPopover(manager: DeviceManager, settings: AppSettings, to url: URL) {
        let batteryImg = StatusBarRenderer.batteryIcon(percent: 80, charging: false, threshold: 20)

        let view = ZStack(alignment: .topTrailing) {
            MacOSWallpaperBackdrop()

            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 14) {
                    Spacer()
                    HStack(spacing: 4) {
                        Image(nsImage: batteryImg)
                            .renderingMode(.template)
                            .foregroundStyle(.white)
                        Text("80%")
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.20))
                    )

                    Image(systemName: "wifi")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                    Image(systemName: "switch.2")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                    Text("Sex 09:26")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.horizontal, 16)
                .frame(height: 30)
                .background(Color.black.opacity(0.36))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.white.opacity(0.10)).frame(height: 0.5)
                }

                PopoverView(
                    manager: manager,
                    settings: settings,
                    onRefresh: {},
                    onRequestPermission: {},
                    onOpenSettings: { _ in },
                    onQuit: {}
                )
                .environment(\.colorScheme, .dark)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.14, green: 0.15, blue: 0.18).opacity(0.95))
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
                .padding(.trailing, 94)
            }
        }
        .frame(width: 460, height: 340)
        .environment(\.colorScheme, .dark)

        saveSwiftUIView(view, size: CGSize(width: 460, height: 340), to: url)
    }

    @MainActor
    private static func renderSettingsWindow(manager: DeviceManager, settings: AppSettings, to url: URL) {
        let contentWidth: CGFloat = 480
        let contentHeight: CGFloat = 575
        let settingsView = SettingsView(
            manager: manager,
            settings: settings,
            selectedTab: .constant(.general)
        )
        .environment(\.colorScheme, .dark)

        let window = NSWindow(
            contentRect: NSRect(x: -5000, y: -5000, width: contentWidth, height: contentHeight),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "Ajustes do BatteryBar"
        window.contentViewController = NSHostingController(rootView: settingsView)
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))

        guard let contentView = window.contentView else { return }
        contentView.layoutSubtreeIfNeeded()

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(contentWidth * 2),
            pixelsHigh: Int(contentHeight * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        rep.size = NSSize(width: contentWidth, height: contentHeight)
        contentView.cacheDisplay(in: contentView.bounds, to: rep)

        let capturedImage = NSImage(size: NSSize(width: contentWidth, height: contentHeight))
        capturedImage.addRepresentation(rep)

        let framed = ZStack {
            MacOSWallpaperBackdrop()

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 12, height: 12)
                        Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 12, height: 12)
                        Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 12, height: 12)
                    }
                    Spacer()
                    Text("Ajustes do BatteryBar")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.88))
                    Spacer()
                    Color.clear.frame(width: 50, height: 12)
                }
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Color(red: 0.16, green: 0.17, blue: 0.20))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                }

                Image(nsImage: capturedImage)
                    .resizable()
                    .frame(width: contentWidth, height: contentHeight)
            }
            .frame(width: contentWidth)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.55), radius: 22, x: 0, y: 12)
        }
        .frame(width: 540, height: 665)

        saveSwiftUIView(framed, size: CGSize(width: 540, height: 665), to: url)
    }

    @MainActor
    private static func saveSwiftUIView<V: View>(_ view: V, size: CGSize, to url: URL) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            fputs("Failed to render \(url.lastPathComponent)\n", stderr)
            exit(1)
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode PNG \(url.lastPathComponent)\n", stderr)
            exit(1)
        }
        try? png.write(to: url)
    }
}

private struct MacOSWallpaperBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.14),
                    Color(red: 0.09, green: 0.14, blue: 0.22),
                    Color(red: 0.05, green: 0.11, blue: 0.16),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(red: 0.13, green: 0.45, blue: 0.56).opacity(0.35), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 420
            )
            RadialGradient(
                colors: [Color(red: 0.10, green: 0.52, blue: 0.34).opacity(0.22), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 380
            )
        }
    }
}

private struct MacOSMenuBarStrip: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "apple.logo")
                .font(.system(size: 13))
            Text("Finder").font(.system(size: 12.5, weight: .semibold))
            Text("Arquivo").font(.system(size: 12.5))
            Spacer()
            Image(systemName: "wifi").font(.system(size: 12))
            Image(systemName: "magnifyingglass").font(.system(size: 12))
            Image(systemName: "switch.2").font(.system(size: 12))
            Text("Sex 09:26").font(.system(size: 12.5, weight: .medium))
        }
        .foregroundStyle(Color.white.opacity(0.88))
        .padding(.horizontal, 16)
        .frame(height: 32)
        .background(Color.black.opacity(0.34))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 0.5)
        }
    }
}

private struct MacBookCameraLensDot: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                .frame(width: 9, height: 9)
            Circle()
                .fill(Color(red: 0.10, green: 0.22, blue: 0.38))
                .frame(width: 4, height: 4)
        }
        .padding(.top, 11)
    }
}
