import SwiftUI

/// Single-display outline matching the app icon geometry (stroke-only).
struct DisplayOutlineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()

        let w = rect.width
        let h = rect.height

        // Proportions tuned to match docs/assets/logo.png
        let screenW = w * 0.84
        let screenH = h * 0.62
        let screenX = (w - screenW) / 2
        let screenY = h * 0.06
        let corner = min(screenW, screenH) * 0.11

        let screen = CGRect(x: screenX, y: screenY, width: screenW, height: screenH)
        path.addRoundedRect(in: screen, cornerSize: CGSize(width: corner, height: corner))

        let centerX = w / 2
        let screenBottom = screenY + screenH
        let baseY = h * 0.93

        let neckTop = screenW * 0.14
        let neckMid = screenW * 0.07
        let baseW = screenW * 0.24
        let neckMidY = screenBottom + (baseY - screenBottom) * 0.42

        // Stand left edge (concave inward)
        path.move(to: CGPoint(x: centerX - neckTop / 2, y: screenBottom))
        path.addCurve(
            to: CGPoint(x: centerX - neckMid / 2, y: neckMidY),
            control1: CGPoint(x: centerX - neckTop / 2, y: screenBottom + (neckMidY - screenBottom) * 0.55),
            control2: CGPoint(x: centerX - neckMid / 2, y: neckMidY - (neckMidY - screenBottom) * 0.25)
        )
        path.addCurve(
            to: CGPoint(x: centerX - baseW / 2, y: baseY),
            control1: CGPoint(x: centerX - neckMid / 2, y: neckMidY + (baseY - neckMidY) * 0.35),
            control2: CGPoint(x: centerX - baseW / 2, y: baseY - (baseY - neckMidY) * 0.45)
        )

        // Base
        path.addLine(to: CGPoint(x: centerX + baseW / 2, y: baseY))

        // Stand right edge
        path.addCurve(
            to: CGPoint(x: centerX + neckMid / 2, y: neckMidY),
            control1: CGPoint(x: centerX + baseW / 2, y: baseY - (baseY - neckMidY) * 0.45),
            control2: CGPoint(x: centerX + neckMid / 2, y: neckMidY + (baseY - neckMidY) * 0.35)
        )
        path.addCurve(
            to: CGPoint(x: centerX + neckTop / 2, y: screenBottom),
            control1: CGPoint(x: centerX + neckMid / 2, y: neckMidY - (neckMidY - screenBottom) * 0.25),
            control2: CGPoint(x: centerX + neckTop / 2, y: screenBottom + (neckMidY - screenBottom) * 0.55)
        )

        return path
    }
}
