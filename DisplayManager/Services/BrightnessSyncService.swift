import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation
import IOKit
import IOKit.pwr_mgt

// IOKit power message — system has finished waking.
private let systemHasPoweredOnMessage: UInt32 = 0xE0000320

@MainActor
final class BrightnessSyncService: ObservableObject {
    @Published private(set) var displays: [DisplayDevice] = []
    @Published var syncEnabled: Bool = UserDefaults.standard.object(forKey: "syncEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(syncEnabled, forKey: "syncEnabled") }
    }
    @Published var launchAtLogin: Bool = LoginItemManager.isEnabled {
        didSet { LoginItemManager.setEnabled(launchAtLogin) }
    }
    @Published private(set) var accessibilityTrusted: Bool = AXIsProcessTrusted()
    @Published var statusMessage: String = ""

    private(set) var lastBuiltInBrightness: Double?

    private let ddc = DDCController.shared
    private let writer = SmoothDDCWriter.shared
    private var pollTimer: Timer?
    private var applyingSync = false
    private var displayCallbackRegistered = false
    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var mediaKeyMonitor: MediaKeyMonitor?
    private var isDraggingSlider = false

    /// ~60 Hz — matches Control Center / trackpad brightness feel.
    private let pollInterval: TimeInterval = 1.0 / 60.0
    private let changeEpsilon: Double = 0.0015

    init() {
        refreshDisplays()
        startPolling()
        registerDisplayReconfiguration()
        registerPowerNotifications()
        registerBrightnessNotifications()
        refreshAccessibilityStatus()
        startMediaKeysIfTrusted()
    }

    func refreshDisplays() {
        ddc.clearCache()
        displays = DisplayEnumerator.makeDevices(ddc: ddc)
        if let builtin = displays.first(where: { $0.kind == .builtIn }) {
            lastBuiltInBrightness = builtin.brightness
        }
        updateStatusMessage()
    }

    func refreshAccessibilityStatus() {
        accessibilityTrusted = AXIsProcessTrusted()
        if accessibilityTrusted {
            startMediaKeysIfTrusted()
        }
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        accessibilityTrusted = AXIsProcessTrustedWithOptions(options)
        startMediaKeysIfTrusted()
    }

    func startMediaKeysIfTrusted() {
        guard AXIsProcessTrusted() else { return }
        if mediaKeyMonitor == nil {
            mediaKeyMonitor = MediaKeyMonitor(service: self)
        }
        mediaKeyMonitor?.start()
        accessibilityTrusted = true
    }

    func setUserDragging(_ dragging: Bool) {
        isDraggingSlider = dragging
    }

    func setBrightness(for displayID: CGDirectDisplayID, value: Double, fromUser: Bool) {
        let clamped = max(0, min(1, value))
        guard let index = displays.firstIndex(where: { $0.id == displayID }) else { return }
        let device = displays[index]

        if device.kind == .builtIn || device.supportsNativeBrightness {
            _ = BuiltInBrightness.set(displayID, value: clamped)
            displays[index].brightness = clamped
            if fromUser {
                lastBuiltInBrightness = clamped
                if syncEnabled {
                    mirrorToExternals(clamped, continuous: true)
                }
            }
            return
        }

        // Optimistic UI — don't block on DDC round-trips.
        displays[index].brightness = clamped
        displays[index].ddcAvailable = true
        writer.setBrightness(displayID, value: clamped, continuous: isDraggingSlider || fromUser)

        if fromUser, syncEnabled, !applyingSync {
            if let builtinID = BuiltInBrightness.builtInDisplayID() {
                _ = BuiltInBrightness.set(builtinID, value: clamped)
                lastBuiltInBrightness = clamped
                if let bi = displays.firstIndex(where: { $0.id == builtinID }) {
                    displays[bi].brightness = clamped
                }
            }
        }
    }

    func adjustFocusedDisplay(by delta: Double) {
        let targetID = focusedDisplayID()
        guard let device = displays.first(where: { $0.id == targetID }) else { return }
        let next = max(0, min(1, device.brightness + delta))
        setBrightness(for: targetID, value: next, fromUser: true)
        OSDController.shared.show(brightness: next, title: device.name)
    }

    func scheduleMirror(to value: Double) {
        mirrorToExternals(value, continuous: true)
    }

    // MARK: - Sync

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollBuiltInBrightness()
            }
        }
        if let pollTimer {
            RunLoop.main.add(pollTimer, forMode: .common)
        }
    }

    private func pollBuiltInBrightness() {
        guard let builtinID = BuiltInBrightness.builtInDisplayID(),
              let current = BuiltInBrightness.get(builtinID)
        else { return }

        if let index = displays.firstIndex(where: { $0.id == builtinID }),
           abs(displays[index].brightness - current) > changeEpsilon {
            displays[index].brightness = current
        }

        let previous = lastBuiltInBrightness
        lastBuiltInBrightness = current

        guard syncEnabled, !applyingSync, !isDraggingSlider else { return }
        guard let previous, abs(previous - current) > changeEpsilon else { return }
        mirrorToExternals(current, continuous: true)
    }

    private func mirrorToExternals(_ value: Double, continuous: Bool) {
        applyingSync = true
        defer { applyingSync = false }

        for index in displays.indices where displays[index].kind == .external {
            let id = displays[index].id
            // Assume DDC stays available after a successful probe; keep UI moving.
            if displays[index].ddcAvailable || ddc.probe(displayID: id) {
                displays[index].ddcAvailable = true
                displays[index].brightness = value
                writer.setBrightness(id, value: value, continuous: continuous)
            }
        }
        updateStatusMessage()
    }

    private func updateStatusMessage() {
        let externals = displays.filter { $0.kind == .external }
        if externals.isEmpty {
            statusMessage = "No external display connected"
        } else if externals.allSatisfy(\.ddcAvailable) {
            let count = externals.count
            statusMessage = syncEnabled
                ? "Syncing \(count) external display\(count == 1 ? "" : "s") with MacBook"
                : "Manual control for \(count) external display\(count == 1 ? "" : "s")"
        } else {
            statusMessage = "Enable DDC/CI in each monitor’s OSD settings"
        }
    }

    private func focusedDisplayID() -> CGDirectDisplayID {
        let mouse = NSEvent.mouseLocation
        for screen in NSScreen.screens {
            if screen.frame.contains(mouse),
               let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
                return id
            }
        }
        return BuiltInBrightness.builtInDisplayID() ?? displays.first?.id ?? CGMainDisplayID()
    }

    // MARK: - System hooks

    private func registerBrightnessNotifications() {
        let center = DistributedNotificationCenter.default()
        let names = [
            "com.apple.CoreBrightness.DisplayBrightnessChanged",
            "com.apple.BezelServices.BrightnessChanged",
            "com.apple.controlcenter.BrightnessChanged"
        ]
        for name in names {
            center.addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.pollBuiltInBrightness()
                }
            }
        }
    }

    private func registerDisplayReconfiguration() {
        let result = CGDisplayRegisterReconfigurationCallback(
            Self.displayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        displayCallbackRegistered = (result == .success)
    }

    private nonisolated static let displayReconfigurationCallback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
        guard let userInfo else { return }
        if flags.contains(.beginConfigurationFlag) { return }
        let service = Unmanaged<BrightnessSyncService>.fromOpaque(userInfo).takeUnretainedValue()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            service.refreshDisplays()
            if service.syncEnabled, let brightness = service.lastBuiltInBrightness {
                service.scheduleMirror(to: brightness)
            }
        }
    }

    private func registerPowerNotifications() {
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOServiceInterestCallback = { refCon, _, messageType, _ in
            guard let refCon else { return }
            let service = Unmanaged<BrightnessSyncService>.fromOpaque(refCon).takeUnretainedValue()
            if messageType == systemHasPoweredOnMessage {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    service.refreshDisplays()
                    if service.syncEnabled,
                       let builtinID = BuiltInBrightness.builtInDisplayID(),
                       let brightness = BuiltInBrightness.get(builtinID) {
                        service.scheduleMirror(to: brightness)
                    }
                }
            }
        }

        var port: IONotificationPortRef?
        var notifier: io_object_t = 0
        let root = IORegisterForSystemPower(selfPtr, &port, callback, &notifier)
        if root != 0 {
            powerPort = port
            powerNotifier = notifier
            if let port {
                IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
            }
            IOObjectRelease(root)
        }
    }
}
