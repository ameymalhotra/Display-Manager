import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var service: BrightnessSyncService
    @State private var draftBrightness: [CGDirectDisplayID: Double] = [:]
    @State private var showingSyncHelp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Display Manager")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
            }

            Text(service.statusMessage)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Toggle("Sync with MacBook brightness", isOn: $service.syncEnabled)
                Button {
                    showingSyncHelp.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("How sync and F1/F2 work")
                .popover(isPresented: $showingSyncHelp, arrowEdge: .bottom) {
                    SyncHelpPopover()
                }
            }

            Divider()

            ForEach(service.displays) { device in
                BrightnessSliderRow(
                    title: device.name,
                    subtitle: device.statusText,
                    value: binding(for: device),
                    enabled: device.kind == .builtIn || device.supportsNativeBrightness || device.ddcAvailable,
                    onEditingChanged: { editing in
                        service.setUserDragging(editing)
                        if !editing {
                            let value = draftBrightness[device.id] ?? device.brightness
                            service.setBrightness(for: device.id, value: value, fromUser: true)
                        }
                    }
                )
            }

            if service.displays.isEmpty {
                Text("No displays detected")
                    .foregroundStyle(.secondary)
            }

            Divider()

            Toggle("Open at Login", isOn: $service.launchAtLogin)

            if !service.accessibilityTrusted {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Optional: grant Accessibility to use F1/F2 on external monitors when sync is off.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Enable Keyboard Brightness Keys") {
                        service.requestAccessibility()
                    }
                }
            }

            HStack {
                Button("Refresh Displays") {
                    service.refreshDisplays()
                }
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 300)
        .onAppear {
            service.refreshAccessibilityStatus()
            syncDrafts()
        }
        .onChange(of: service.displays) { _, _ in
            syncDrafts()
        }
    }

    private func binding(for device: DisplayDevice) -> Binding<Double> {
        Binding(
            get: { draftBrightness[device.id] ?? device.brightness },
            set: { newValue in
                draftBrightness[device.id] = newValue
                service.setBrightness(for: device.id, value: newValue, fromUser: true)
            }
        )
    }

    private func syncDrafts() {
        var next = draftBrightness
        for device in service.displays {
            if next[device.id] == nil {
                next[device.id] = device.brightness
            } else if abs((next[device.id] ?? 0) - device.brightness) > 0.02 {
                next[device.id] = device.brightness
            }
        }
        draftBrightness = next
    }
}

private struct SyncHelpPopover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How Sync & F1 / F2 Work")
                .font(.system(size: 13, weight: .semibold))

            Group {
                helpRow(
                    title: "Sync ON",
                    body: "Press F1 / F2 (brightness keys) as usual. macOS changes your MacBook brightness, and Display Manager automatically mirrors that level to every connected external monitor."
                )
                helpRow(
                    title: "Turning Sync ON",
                    body: "All displays snap to the brightness of the screen under your cursor. If that display can’t be read, your MacBook brightness is used instead."
                )
                helpRow(
                    title: "Sync OFF",
                    body: "F1 / F2 only control the display under your cursor. To drive external monitors with the keys, grant Accessibility permission."
                )
                helpRow(
                    title: "Sliders",
                    body: "Use the menu sliders anytime. With sync on, moving any slider keeps MacBook and externals aligned."
                )
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    private func helpRow(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
            Text(body)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
