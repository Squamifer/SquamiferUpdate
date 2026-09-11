// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
// Original vector construction. Run: swift script/generate_icon.swift
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("SquamiferUpdate/Resources/App.icon/Assets")
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

func mark() {
    for angle: CGFloat in [0, 180] {
        let transform = AffineTransform(translationByX: 512, byY: 512)
        var rotation = AffineTransform(rotationByDegrees: angle)
        rotation.append(transform)
        let curve = NSBezierPath()
        curve.move(to: NSPoint(x: -253, y: -108))
        curve.curve(to: NSPoint(x: 189, y: 207), controlPoint1: NSPoint(x: -369, y: 188), controlPoint2: NSPoint(x: -39, y: 376))
        curve.transform(using: rotation)
        curve.lineWidth = 86
        curve.lineCapStyle = .round
        curve.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 108, y: 233))
        arrow.line(to: NSPoint(x: 240, y: 119))
        arrow.line(to: NSPoint(x: 267, y: 298))
        arrow.close()
        arrow.transform(using: rotation)
        arrow.fill()
    }
    // Small scale-shaped aperture: a restrained Squamifer signature.
    let scale = NSBezierPath()
    scale.move(to: NSPoint(x: 463, y: 530))
    scale.curve(to: NSPoint(x: 512, y: 460), controlPoint1: NSPoint(x: 470, y: 486), controlPoint2: NSPoint(x: 491, y: 466))
    scale.curve(to: NSPoint(x: 561, y: 530), controlPoint1: NSPoint(x: 533, y: 466), controlPoint2: NSPoint(x: 554, y: 486))
    scale.close()
    scale.fill()
}

func render(size: Int, preview: Bool) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    if preview {
        let background = NSBezierPath(roundedRect: NSRect(x: 22, y: 22, width: 980, height: 980), xRadius: 220, yRadius: 220)
        NSGradient(starting: NSColor(srgbRed: 0.05, green: 0.20, blue: 0.23, alpha: 1), ending: NSColor(srgbRed: 0.025, green: 0.07, blue: 0.12, alpha: 1))!.draw(in: background, angle: -65)
        NSColor(srgbRed: 0.39, green: 0.95, blue: 0.79, alpha: 1).set()
    } else { NSColor.white.set() }
    mark()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try render(size: 1024, preview: false).write(to: assets.appendingPathComponent("Orbit.png"))
let design = root.appendingPathComponent("design")
try FileManager.default.createDirectory(at: design, withIntermediateDirectories: true)
try render(size: 1024, preview: true).write(to: design.appendingPathComponent("Icon-preview.png"))
print("Generated original Orbit mark and preview.")
