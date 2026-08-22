import CoreGraphics
import Foundation
import IOKit

/// Apple Silicon DDC/CI over IOAVService (USB-C / DisplayPort Alt Mode).
/// Optimized for continuous brightness tracking: cached AV services, fast writes, skip duplicates.
final class DDCController: @unchecked Sendable {
    static let shared = DDCController()

    private let brightnessVCP: UInt8 = 0x10
    private let ddcAddress: UInt8 = 0x37
    private let dataAddress: UInt8 = 0x51

    private var maxCache: [CGDirectDisplayID: UInt16] = [:]
    private var serviceCache: [CGDirectDisplayID: CFTypeRef] = [:]
    private var lastWrittenVCP: [CGDirectDisplayID: UInt16] = [:]
    private let lock = NSLock()

    private typealias CreateWithServiceFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias ReadI2CFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private typealias WriteI2CFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    nonisolated(unsafe) private static let ioKitHandle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/Frameworks/IOKit.framework/IOKit",
        RTLD_LAZY
    )

    private static let createWithService: CreateWithServiceFn? = {
        guard let handle = ioKitHandle, let sym = dlsym(handle, "IOAVServiceCreateWithService") else { return nil }
        return unsafeBitCast(sym, to: CreateWithServiceFn.self)
    }()

    private static let readI2C: ReadI2CFn? = {
        guard let handle = ioKitHandle, let sym = dlsym(handle, "IOAVServiceReadI2C") else { return nil }
        return unsafeBitCast(sym, to: ReadI2CFn.self)
    }()

    private static let writeI2C: WriteI2CFn? = {
        guard let handle = ioKitHandle, let sym = dlsym(handle, "IOAVServiceWriteI2C") else { return nil }
        return unsafeBitCast(sym, to: WriteI2CFn.self)
    }()

    #if arch(arm64)
    static let isSupportedPlatform = true
    #else
    static let isSupportedPlatform = false
    #endif

    func probe(displayID: CGDirectDisplayID) -> Bool {
        guard Self.isSupportedPlatform, CGDisplayIsBuiltin(displayID) == 0 else { return false }
        return getBrightness(displayID) != nil
    }

    func getBrightness(_ displayID: CGDirectDisplayID) -> Double? {
        guard let reply = readVCP(displayID: displayID, command: brightnessVCP), reply.max > 0 else { return nil }
        lock.lock()
        maxCache[displayID] = reply.max
        lastWrittenVCP[displayID] = reply.current
        lock.unlock()
        return Double(reply.current) / Double(reply.max)
    }

    /// Fast continuous write used while the MacBook slider/keys are moving.
    /// Skips identical VCP values and avoids slow retries/sleeps on the happy path.
    @discardableResult
    func setBrightnessFast(_ displayID: CGDirectDisplayID, value: Double) -> Bool {
        setBrightness(displayID, value: value, continuous: true)
    }

    @discardableResult
    func setBrightness(_ displayID: CGDirectDisplayID, value: Double, continuous: Bool = false) -> Bool {
        let clamped = max(0, min(1, value))
        guard let maxValue = resolvedMax(for: displayID) else { return false }
        let ddcValue = min(UInt16((clamped * Double(maxValue)).rounded()), maxValue)

        lock.lock()
        let previous = lastWrittenVCP[displayID]
        lock.unlock()
        if previous == ddcValue { return true }

        let ok = writeVCP(
            displayID: displayID,
            command: brightnessVCP,
            value: ddcValue,
            continuous: continuous
        )
        if ok {
            lock.lock()
            lastWrittenVCP[displayID] = ddcValue
            lock.unlock()
        } else if continuous {
            // Drop cache so the next reliable write re-resolves the AV service.
            invalidateService(for: displayID)
        }
        return ok
    }

    func clearCache() {
        lock.lock()
        maxCache.removeAll()
        serviceCache.removeAll()
        lastWrittenVCP.removeAll()
        lock.unlock()
    }

    func hasService(for displayID: CGDirectDisplayID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return serviceCache[displayID] != nil
    }

    /// Rebuilds display → AV service mappings using scored EDID matching (supports multiple identical monitors).
    func refreshServiceMap(for displayIDs: [CGDirectDisplayID]) {
        guard Self.isSupportedPlatform, let create = Self.createWithService else { return }

        let externalIDs = displayIDs.filter { CGDisplayIsBuiltin($0) == 0 }
        let proxies = collectExternalProxies()
        defer {
            for proxy in proxies {
                IOObjectRelease(proxy.entry)
            }
        }

        var scored: [Int: [(displayID: CGDirectDisplayID, proxyIndex: Int)]] = [:]
        for displayID in externalIDs {
            for (index, proxy) in proxies.enumerated() {
                let score = matchScore(
                    displayID: displayID,
                    proxyVendor: proxy.vendor,
                    proxyModel: proxy.model,
                    proxySerial: proxy.serial
                )
                if score > 0 {
                    scored[score, default: []].append((displayID, index))
                }
            }
        }

        var assignedDisplays = Set<CGDirectDisplayID>()
        var assignedProxies = Set<Int>()
        var newMap: [CGDirectDisplayID: CFTypeRef] = [:]

        for score in (1...20).reversed() {
            guard let pairs = scored[score] else { continue }
            for pair in pairs {
                guard !assignedDisplays.contains(pair.displayID),
                      !assignedProxies.contains(pair.proxyIndex)
                else { continue }
                let entry = proxies[pair.proxyIndex].entry
                guard let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
                newMap[pair.displayID] = service
                assignedDisplays.insert(pair.displayID)
                assignedProxies.insert(pair.proxyIndex)
            }
        }

        // Fallback: one proxy left, one display left — pair them.
        for displayID in externalIDs where !assignedDisplays.contains(displayID) {
            if let index = proxies.indices.first(where: { !assignedProxies.contains($0) }) {
                let entry = proxies[index].entry
                if let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() {
                    newMap[displayID] = service
                    assignedDisplays.insert(displayID)
                    assignedProxies.insert(index)
                }
            }
        }

        lock.lock()
        serviceCache = newMap
        lock.unlock()
    }

    private func matchScore(
        displayID: CGDirectDisplayID,
        proxyVendor: UInt32,
        proxyModel: UInt32,
        proxySerial: UInt32
    ) -> Int {
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        var score = 0

        if vendor != 0, vendor == proxyVendor { score += 4 }
        if model != 0, model == proxyModel { score += 4 }
        if serial != 0, proxySerial != 0, serial == proxySerial { score += 8 }
        if vendor == proxyVendor, model == proxyModel, score >= 8 { score += 2 }
        return score
    }

    private func resolvedMax(for displayID: CGDirectDisplayID) -> UInt16? {
        lock.lock()
        if let cached = maxCache[displayID] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        if let reply = readVCP(displayID: displayID, command: brightnessVCP), reply.max > 0 {
            lock.lock()
            maxCache[displayID] = reply.max
            lock.unlock()
            return reply.max
        }

        // Prefer a default so continuous writes stay responsive even if first read is slow.
        return 100
    }

    private func invalidateService(for displayID: CGDirectDisplayID) {
        lock.lock()
        serviceCache.removeValue(forKey: displayID)
        lock.unlock()
    }

    // MARK: - VCP I/O

    private func readVCP(displayID: CGDirectDisplayID, command: UInt8) -> (current: UInt16, max: UInt16)? {
        guard let service = cachedOrResolveService(for: displayID),
              let writeI2C = Self.writeI2C,
              let readI2C = Self.readI2C
        else { return nil }

        var send: [UInt8] = [command]
        var reply = [UInt8](repeating: 0, count: 11)

        for attempt in 0..<3 {
            if perform(
                service: service,
                send: &send,
                reply: &reply,
                writeI2C: writeI2C,
                readI2C: readI2C,
                continuous: false
            ) {
                let maxValue = UInt16(reply[6]) << 8 | UInt16(reply[7])
                let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
                return (current, maxValue)
            }
            if attempt < 2 { usleep(15_000) }
        }
        invalidateService(for: displayID)
        return nil
    }

    private func writeVCP(
        displayID: CGDirectDisplayID,
        command: UInt8,
        value: UInt16,
        continuous: Bool
    ) -> Bool {
        guard let service = cachedOrResolveService(for: displayID),
              let writeI2C = Self.writeI2C
        else { return false }

        var send: [UInt8] = [command, UInt8(value >> 8), UInt8(value & 0xFF)]
        var emptyReply: [UInt8] = []

        let attempts = continuous ? 1 : 3
        for attempt in 0..<attempts {
            if perform(
                service: service,
                send: &send,
                reply: &emptyReply,
                writeI2C: writeI2C,
                readI2C: nil,
                continuous: continuous
            ) {
                return true
            }
            if !continuous, attempt < attempts - 1 {
                usleep(12_000)
            }
        }
        return false
    }

    private func perform(
        service: CFTypeRef,
        send: inout [UInt8],
        reply: inout [UInt8],
        writeI2C: WriteI2CFn,
        readI2C: ReadI2CFn?,
        continuous: Bool
    ) -> Bool {
        var packet: [UInt8] = [UInt8(0x80 | (send.count + 1)), UInt8(send.count)] + send + [0]
        let chkSeed: UInt8 = send.count == 1
            ? (ddcAddress << 1)
            : ((ddcAddress << 1) ^ dataAddress)
        packet[packet.count - 1] = checksum(seed: chkSeed, data: packet, endInclusive: packet.count - 2)

        // Continuous mode: one immediate write. Reliable mode: short settle + one retry.
        let writeCycles = continuous ? 1 : 2
        var success = false
        for cycle in 0..<writeCycles {
            if !continuous, cycle > 0 {
                usleep(4_000)
            }
            success = packet.withUnsafeMutableBytes { buf in
                writeI2C(service, UInt32(ddcAddress), UInt32(dataAddress), buf.baseAddress!, UInt32(buf.count))
            } == KERN_SUCCESS
            if continuous { break }
        }

        guard success else { return false }

        if !reply.isEmpty, let readI2C {
            usleep(40_000)
            let readOK = reply.withUnsafeMutableBytes { buf in
                readI2C(service, UInt32(ddcAddress), 0, buf.baseAddress!, UInt32(buf.count))
            } == KERN_SUCCESS
            guard readOK else { return false }
            let expected = checksum(seed: 0x50, data: reply, endInclusive: reply.count - 2)
            return expected == reply[reply.count - 1]
        }

        return success
    }

    private func checksum(seed: UInt8, data: [UInt8], endInclusive: Int) -> UInt8 {
        var value = seed
        guard endInclusive >= 0 else { return value }
        for index in 0...endInclusive {
            value ^= data[index]
        }
        return value
    }

    // MARK: - Service matching / cache

    private func cachedOrResolveService(for displayID: CGDirectDisplayID) -> CFTypeRef? {
        lock.lock()
        if let cached = serviceCache[displayID] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        refreshServiceMap(for: DisplayEnumerator.activeDisplayIDs())
        lock.lock()
        let cached = serviceCache[displayID]
        lock.unlock()
        return cached
    }

    private struct ProxyCandidate {
        let entry: io_service_t
        let vendor: UInt32
        let model: UInt32
        let serial: UInt32
    }

    private func collectExternalProxies() -> [ProxyCandidate] {
        var results: [ProxyCandidate] = []
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("DCPAVServiceProxy"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            let current = service
            service = IOIteratorNext(iterator)

            var properties: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(current, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = properties?.takeRetainedValue() as? [String: Any]
            else {
                IOObjectRelease(current)
                continue
            }

            let location = (dict["Location"] as? String ?? "").lowercased()
            guard location == "external" else {
                IOObjectRelease(current)
                continue
            }

            var vendor: UInt32 = 0
            var model: UInt32 = 0
            var serial: UInt32 = 0

            if let edid = dict["EDID"] as? Data, edid.count >= 12 {
                vendor = UInt32(edid[8]) << 8 | UInt32(edid[9])
                model = UInt32(edid[11]) << 8 | UInt32(edid[10])
            } else if let uuid = dict["EDID UUID"] as? String {
                let cleaned = uuid.replacingOccurrences(of: "-", with: "")
                if cleaned.count >= 8,
                   let v = UInt32(cleaned.prefix(4), radix: 16),
                   let m = UInt32(cleaned.dropFirst(4).prefix(4), radix: 16) {
                    vendor = v
                    model = ((m & 0xFF) << 8) | ((m >> 8) & 0xFF)
                }
            }

            if let attrs = dict["DisplayAttributes"] as? [String: Any],
               let product = attrs["ProductAttributes"] as? [String: Any],
               let sn = product["SerialNumber"] as? Int64 {
                serial = UInt32(truncatingIfNeeded: sn)
            }

            results.append(ProxyCandidate(entry: current, vendor: vendor, model: model, serial: serial))
        }

        return results
    }
}
