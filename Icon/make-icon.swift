import AppKit

let canvas: CGFloat = 1024
let tileInset: CGFloat = 100
let tileCornerRadius: CGFloat = 185
let highlightWidth: CGFloat = 6

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: size / canvas, y: size / canvas)

    let body = CGRect(x: 0, y: 0, width: canvas, height: canvas).insetBy(dx: tileInset, dy: tileInset)
    let shape = CGPath(roundedRect: body, cornerWidth: tileCornerRadius, cornerHeight: tileCornerRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.27, green: 0.30, blue: 0.36, alpha: 1).cgColor,
        NSColor(red: 0.13, green: 0.14, blue: 0.17, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: body.midX, y: body.maxY), end: CGPoint(x: body.midX, y: body.minY), options: [])
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    ctx.setLineWidth(highlightWidth)
    let half = highlightWidth / 2
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: half, dy: half), cornerWidth: tileCornerRadius - half, cornerHeight: tileCornerRadius - half, transform: nil))
    ctx.strokePath()
    ctx.restoreGState()

    let check = CGMutablePath()
    check.move(to: CGPoint(x: 330, y: 520))
    check.addLine(to: CGPoint(x: 450, y: 395))
    check.addLine(to: CGPoint(x: 700, y: 650))
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(check)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(84)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Icon")
let iconset = dir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = drawIcon(size: CGFloat(base * scale)).representation(using: .png, properties: [:])!
        try data.write(to: iconset.appendingPathComponent(name))
    }
}
try drawIcon(size: canvas).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", dir.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed with status \(iconutil.terminationStatus)") }
try FileManager.default.removeItem(at: iconset)
print("Wrote \(dir.appendingPathComponent("AppIcon.icns").path)")
