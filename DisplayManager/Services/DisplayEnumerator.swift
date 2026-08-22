import AppKit
import CoreGraphics
import Foundation

enum DisplayEnumerator {
    static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        return Array(displays.prefix(Int(count)))
    }

    static func name(for displayID: CGDirectDisplayID) -> String {
        for screen in NSScreen.screens {
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            if let screenID = screen.deviceDescription[key] as? CGDirectDisplayID, screenID == displayID {
                return screen.localizedName
            }
        }
        if CGDisplayIsBuiltin(displayID) != 0 {
            return "Built-in Display"
        }
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        if vendor != 0 || model != 0 {
            return String(format: "External Display (%04X:%04X)", vendor, model)
        }
        return "External Display"
    }

    static func makeDevices(ddc: DDCController) -> [DisplayDevice] {
        ddc.refreshServiceMap(for: activeDisplayIDs())
        return activeDisplayIDs().map { id in
            let builtin = CGDisplayIsBuiltin(id) != 0
            let native = BuiltInBrightness.canControl(id)
            let brightness: Double
            let ddcAvailable: Bool

            if builtin || native {
                brightness = BuiltInBrightness.get(id) ?? 0.5
                ddcAvailable = false
            } else {
                let probed = ddc.getBrightness(id)
                ddcAvailable = probed != nil || ddc.hasService(for: id)
                brightness = probed ?? 0.5
            }

            return DisplayDevice(
                id: id,
                name: name(for: id),
                kind: builtin ? .builtIn : .external,
                brightness: brightness,
                ddcAvailable: ddcAvailable,
                supportsNativeBrightness: native
            )
        }
    }
}
