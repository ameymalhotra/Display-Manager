import CoreGraphics
import Foundation

/// Latest-wins DDC brightness writer on a dedicated serial queue.
/// Keeps the main thread free and always converges to the newest slider value.
final class SmoothDDCWriter: @unchecked Sendable {
    static let shared = SmoothDDCWriter()

    private let queue = DispatchQueue(label: "com.displaymanager.ddc-writer", qos: .userInteractive)
    private let ddc = DDCController.shared

    private var pending: [CGDirectDisplayID: Double] = [:]
    private var inFlight: Set<CGDirectDisplayID> = []
    private var lastCommitted: [CGDirectDisplayID: Double] = [:]
    private let lock = NSLock()

    /// Enqueue a brightness target. UI should update optimistically; this only talks DDC.
    func setBrightness(_ displayID: CGDirectDisplayID, value: Double, continuous: Bool = true) {
        let clamped = max(0, min(1, value))
        lock.lock()
        if let committed = lastCommitted[displayID], abs(committed - clamped) < 0.0005, pending[displayID] == nil {
            lock.unlock()
            return
        }
        pending[displayID] = clamped
        let shouldKick = !inFlight.contains(displayID)
        if shouldKick {
            inFlight.insert(displayID)
        }
        lock.unlock()

        if shouldKick {
            pump(displayID: displayID, continuous: continuous)
        }
    }

    func flush(_ displayID: CGDirectDisplayID, value: Double) {
        setBrightness(displayID, value: value, continuous: false)
    }

    private func pump(displayID: CGDirectDisplayID, continuous: Bool) {
        queue.async { [weak self] in
            guard let self else { return }

            while true {
                self.lock.lock()
                guard let target = self.pending.removeValue(forKey: displayID) else {
                    self.inFlight.remove(displayID)
                    self.lock.unlock()
                    return
                }
                self.lock.unlock()

                let ok = continuous
                    ? self.ddc.setBrightnessFast(displayID, value: target)
                    : self.ddc.setBrightness(displayID, value: target, continuous: false)

                self.lock.lock()
                if ok {
                    self.lastCommitted[displayID] = target
                }
                // Loop again if a newer value arrived while writing.
                if self.pending[displayID] == nil {
                    self.inFlight.remove(displayID)
                    self.lock.unlock()
                    return
                }
                self.lock.unlock()
                // Tiny yield so a burst of slider events collapses to the latest sample.
                usleep(1_500)
            }
        }
    }
}
