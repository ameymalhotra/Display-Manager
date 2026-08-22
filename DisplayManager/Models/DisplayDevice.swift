import CoreGraphics
import Foundation

enum DisplayKind: String, Codable, Sendable {
    case builtIn
    case external
}

struct DisplayDevice: Identifiable, Hashable, Sendable {
    let id: CGDirectDisplayID
    let name: String
    let kind: DisplayKind
    var brightness: Double
    var ddcAvailable: Bool
    var supportsNativeBrightness: Bool

    var statusText: String {
        switch kind {
        case .builtIn:
            return "Built-in"
        case .external:
            if ddcAvailable {
                return "DDC ready"
            }
            return "DDC unavailable — enable DDC/CI in OSD"
        }
    }
}
