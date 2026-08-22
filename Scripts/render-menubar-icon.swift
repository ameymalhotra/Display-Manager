import AppKit
import CoreGraphics

func addDisplayOutline(to path: CGMutablePath, in rect: CGRect) {
    let w = rect.width
    let h = rect.height
    let screenW = w * 0.84
    let screenH = h * 0.62
    let screenX = rect.minX + (w - screenW) / 2
    let screenY = rect.minY + h * 0.06
    let corner = min(screenW, screenH) * 0.11

    path.addRoundedRect(
        in: CGRect(x: screenX, y: screenY, width: screenW, height: screenH),
        cornerWidth: corner,
        cornerHeight: corner
    )

    let centerX = rect.midX
    let screenBottom = screenY + screenH
    let baseY = rect.minY + h * 0.93
    let neckTop = screenW * 0.14
    let neckMid = screenW * 0.07
    let baseW = screenW * 0.24
    let neckMidY = screenBottom + (baseY - screenBottom) * 0.42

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
    path.addLine(to: CGPoint(x: centerX + baseW / 2, y: baseY))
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
}

func renderMenuBarPNG(size: Int, lineWidth: CGFloat, path: String) throws {
    let pixels = size
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "render", code: 1)
    }

    ctx.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))

    // CGContext origin is bottom-left; flip so the monitor draws upright.
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: 1, y: -1)

    let inset = CGFloat(pixels) * 0.12
    let drawRect = CGRect(
        x: inset,
        y: inset,
        width: CGFloat(pixels) - inset * 2,
        height: CGFloat(pixels) - inset * 2
    )

    let cgPath = CGMutablePath()
    addDisplayOutline(to: cgPath, in: drawRect)

    ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(cgPath)
    ctx.strokePath()

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "render", code: 2)
    }

    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: pixels, height: pixels)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "render", code: 3)
    }
    try data.write(to: URL(fileURLWithPath: path))
}

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath + "/DisplayManager/Assets.xcassets/MenuBarIcon.imageset"

try renderMenuBarPNG(size: 18, lineWidth: 1.9, path: outDir + "/menubar.png")
try renderMenuBarPNG(size: 36, lineWidth: 3.4, path: outDir + "/menubar@2x.png")
print("Rendered menu bar icons to \(outDir)")
