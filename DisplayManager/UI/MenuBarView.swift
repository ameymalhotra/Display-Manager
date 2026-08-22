import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var service: BrightnessSyncService
    @State private var draftBrightness: [CGDirectDisplayID: Double] = [:]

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

            Toggle("Sync with MacBook brightness", isOn: $service.syncEnabled)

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
                    Text("Keyboard brightness keys (F1/F2) can control external monitors too.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("Grant Accessibility, then keys adjust whichever display your cursor is on — and sync keeps externals matched.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Enable Keyboard Brightness Keys") {
                        service.requestAccessibility()
                    }
                }
            } else {
                Text("F1/F2 adjust the display under your cursor (MacBook or external). With sync on, all DDC monitors follow.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
