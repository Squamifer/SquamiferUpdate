// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
// Reproducible vector masks for Icon Composer. Glass, highlights and refraction are rendered by macOS.
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("SquamiferUpdate/Resources/App.icon/Assets")
let design = root.appendingPathComponent("design")
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: design, withIntermediateDirectories: true)

func arrow(rotated: Bool) {
    NSGraphicsContext.saveGraphicsState()
    if rotated {
        let context = NSGraphicsContext.current!.cgContext
        context.translateBy(x: 512, y: 512)
        context.rotate(by: .pi)
        context.translateBy(x: -512, y: -512)
    }
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 260, startAngle: 150, endAngle: 30, clockwise: true)
    arc.lineWidth = 84; arc.lineCapStyle = .round; arc.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 773, y: 570))
    head.curve(to: NSPoint(x: 793, y: 710), controlPoint1: NSPoint(x: 783, y: 565), controlPoint2: NSPoint(x: 805, y: 715))
    head.line(to: NSPoint(x: 655, y: 637))
    head.curve(to: NSPoint(x: 773, y: 570), controlPoint1: NSPoint(x: 645, y: 630), controlPoint2: NSPoint(x: 769, y: 576))
    head.close(); head.fill()
    NSGraphicsContext.restoreGraphicsState()
}
func scale() {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 454, y: 538))
    path.curve(to: NSPoint(x: 512, y: 463), controlPoint1: NSPoint(x: 459, y: 499), controlPoint2: NSPoint(x: 492, y: 470))
    path.curve(to: NSPoint(x: 570, y: 538), controlPoint1: NSPoint(x: 532, y: 470), controlPoint2: NSPoint(x: 565, y: 499))
    path.curve(to: NSPoint(x: 454, y: 538), controlPoint1: NSPoint(x: 554, y: 555), controlPoint2: NSPoint(x: 470, y: 555))
    path.close(); path.fill()
}
func render(layer: Int?, preview: Bool = false) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    if preview {
        let background = NSBezierPath(roundedRect: NSRect(x: 22, y: 22, width: 980, height: 980), xRadius: 220, yRadius: 220)
        NSGradient(starting: NSColor(srgbRed: 0.62, green: 0.85, blue: 0.95, alpha: 1), ending: NSColor(srgbRed: 0.08, green: 0.35, blue: 0.54, alpha: 1))!.draw(in: background, angle: -65)
    }
    NSColor.white.set()
    if layer == nil || layer == 0 { arrow(rotated: false) }
    if preview { NSColor(srgbRed: 0.53, green: 1, blue: 0.86, alpha: 1).set() }
    if layer == nil || layer == 1 { arrow(rotated: true) }
    NSColor.white.set()
    if layer == nil || layer == 2 { scale() }
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for (index, name) in ["Orbit-Upper", "Orbit-Lower", "Scale"].enumerated() {
    try render(layer: index).write(to: assets.appendingPathComponent(name + ".png"))
}
try render(layer: nil, preview: true).write(to: design.appendingPathComponent("Icon-preview.png"))
print("Generated three independent glass masks and a flat geometry proof.")
