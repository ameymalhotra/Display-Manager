import AppKit
import ApplicationServices
import Foundation

/// Intercepts brightness keys when sync is off (to control externals).
/// When sync is on, events pass through to macOS — polling mirrors to externals.
final class MediaKeyMonitor: @unchecked Sendable {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private weak var service: BrightnessSyncService?
    private let step: Double = 1.0 / 16.0

    private let brightnessUp = 2
    private let brightnessDown = 1

    init(service: BrightnessSyncService) {
        self.service = service
    }

    deinit {
        stop()
    }

    func start() {
        stop()
        guard AXIsProcessTrusted() else { return }

        let systemDefinedType = CGEventType(rawValue: 14)!
        let mask = CGEventMask(1 << systemDefinedType.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<MediaKeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handle(event: event, type: type)
            },
            userInfo: refcon
        ) else { return }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handle(event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type.rawValue == 14,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8
        else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = (nsEvent.data1 & 0xFFFF_0000) >> 16
        let keyFlags = nsEvent.data1 & 0x0000_FFFF
        let keyState = (keyFlags & 0xFF00) >> 8
        let isKeyDown = keyState == 0xA

        guard isKeyDown else {
            return Unmanaged.passUnretained(event)
        }

        guard keyCode == brightnessUp || keyCode == brightnessDown else {
            return Unmanaged.passUnretained(event)
        }

        // Sync on: never swallow — macOS adjusts the MacBook, polling mirrors externals.
        let syncOn = UserDefaults.standard.object(forKey: "syncEnabled") as? Bool ?? true
        if syncOn {
            return Unmanaged.passUnretained(event)
        }

        let delta = keyCode == brightnessUp ? step : -step
        DispatchQueue.main.async { [weak self] in
            self?.service?.adjustFocusedDisplay(by: delta)
        }
        return nil
    }
}
