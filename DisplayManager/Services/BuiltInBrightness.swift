import CoreGraphics
import Foundation

/// Reads and writes brightness for Apple-managed displays via private DisplayServices.
enum BuiltInBrightness {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeBrightnessFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias BrightnessChangedFn = @convention(c) (CGDirectDisplayID, Double) -> Int32

    nonisolated(unsafe) private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_LAZY
    )

    private static let getFn: GetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(sym, to: GetBrightnessFn.self)
    }()

    private static let setFn: SetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(sym, to: SetBrightnessFn.self)
    }()

    private static let canChangeFn: CanChangeBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesCanChangeBrightness") else { return nil }
        return unsafeBitCast(sym, to: CanChangeBrightnessFn.self)
    }()

    private static let changedFn: BrightnessChangedFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesBrightnessChanged") else { return nil }
        return unsafeBitCast(sym, to: BrightnessChangedFn.self)
    }()

    static func canControl(_ displayID: CGDirectDisplayID) -> Bool {
        if CGDisplayIsBuiltin(displayID) != 0 { return true }
        guard let canChangeFn else { return false }
        return canChangeFn(displayID)
    }

    static func get(_ displayID: CGDirectDisplayID) -> Double? {
        guard let getFn else { return nil }
        var value: Float = 0
        guard getFn(displayID, &value) == 0 else { return nil }
        return Double(value)
    }

    @discardableResult
    static func set(_ displayID: CGDirectDisplayID, value: Double) -> Bool {
        guard let setFn else { return false }
        let clamped = Float(max(0, min(1, value)))
        guard setFn(displayID, clamped) == 0 else { return false }
        _ = changedFn?(displayID, Double(clamped))
        return true
    }

    static func builtInDisplayID() -> CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return nil }
        for index in 0..<Int(count) where CGDisplayIsBuiltin(displays[index]) != 0 {
            return displays[index]
        }
        return nil
    }
}
