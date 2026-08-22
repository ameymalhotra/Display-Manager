import AppKit
import SwiftUI

@MainActor
final class OSDController {
    static let shared = OSDController()

    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    func show(brightness: Double, title: String) {
        let percent = Int((brightness * 100).rounded())
        let content = OSDView(title: title, percent: percent, brightness: brightness)

        let hosting = NSHostingView(rootView: content)
        hosting.frame = NSRect(x: 0, y: 0, width: 220, height: 88)

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = hosting

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            let x = frame.midX - hosting.frame.width / 2
            let y = frame.minY + 48
            panel.setFrame(NSRect(x: x, y: y, width: hosting.frame.width, height: hosting.frame.height), display: true)
        }

        panel.orderFrontRegardless()
        scheduleHide()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 88),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    private func scheduleHide() {
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}

private struct OSDView: View {
    let title: String
    let percent: Int
    let brightness: Double

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Image(systemName: brightnessIcon)
                    .font(.system(size: 18, weight: .semibold))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.12))
                        Capsule()
                            .fill(Color.primary.opacity(0.85))
                            .frame(width: max(8, geo.size.width * brightness))
                    }
                }
                .frame(height: 8)
                Text("\(percent)%")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .frame(width: 40, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 220, height: 88)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var brightnessIcon: String {
        if brightness < 0.25 { return "sun.min" }
        if brightness > 0.75 { return "sun.max.fill" }
        return "sun.max"
    }
}
