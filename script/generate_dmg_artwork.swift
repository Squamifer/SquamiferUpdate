// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
// Editable, deterministic artwork for Finder's installation window; no runtime effect.
import AppKit

guard CommandLine.arguments.count == 3 else { fatalError("Usage: swift generate_dmg_artwork.swift OUTPUT_DIR VERSION") }
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let version = CommandLine.arguments[2]
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let width = 760.0, height = 520.0
let ink = NSColor(srgbRed: 0.08, green: 0.19, blue: 0.27, alpha: 1)
let secondary = NSColor(srgbRed: 0.26, green: 0.37, blue: 0.43, alpha: 1)
func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NSRect { NSRect(x: x, y: height - y - h, width: w, height: h) }
func text(_ value: String, x: Double, y: Double, size: Double, weight: NSFont.Weight = .regular, color: NSColor = ink, width: Double = 680) {
    let style = NSMutableParagraphStyle(); style.lineSpacing = 4
    (value as NSString).draw(in: rect(x, y, width, 90), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style])
}
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width) * scale, pixelsHigh: Int(height) * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    // AppKit derives the Retina transform from bitmap.size and the pixel dimensions.
    // Scaling this context again would crop the 2x representation in Finder.
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGradient(colors: [NSColor(srgbRed: 0.95, green: 0.98, blue: 0.98, alpha: 1), NSColor(srgbRed: 0.84, green: 0.93, blue: 0.97, alpha: 1)])!.draw(in: rect(0, 0, width, height), angle: -28)
    let card = NSBezierPath(roundedRect: rect(30, 145, 700, 213), xRadius: 30, yRadius: 30)
    NSColor.white.withAlphaComponent(0.48).setFill(); card.fill()
    NSColor.white.withAlphaComponent(0.9).setStroke(); card.lineWidth = 1; card.stroke()
    text("SQUAMIFER", x: 40, y: 28, size: 11, weight: .semibold, color: secondary)
    text("Squamifer Update", x: 38, y: 49, size: 34, weight: .semibold)
    text("Vos applications, simplement à jour.", x: 40, y: 98, size: 16, color: secondary)
    let badge = NSBezierPath(roundedRect: rect(654, 36, 68, 28), xRadius: 14, yRadius: 14)
    NSColor.white.withAlphaComponent(0.7).setFill(); badge.fill()
    text("v" + version, x: 668, y: 42, size: 11, weight: .medium, width: 50)
    text("Glissez l’application dans Applications", x: 204, y: 163, size: 15, weight: .medium)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 352, y: height - 252)); arrow.line(to: NSPoint(x: 408, y: height - 252))
    arrow.move(to: NSPoint(x: 396, y: height - 240)); arrow.line(to: NSPoint(x: 408, y: height - 252)); arrow.line(to: NSPoint(x: 396, y: height - 264))
    arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round; arrow.lineWidth = 3
    NSColor(srgbRed: 0.28, green: 0.54, blue: 0.67, alpha: 0.75).setStroke(); arrow.stroke()
    text("Bienvenue sur votre Mac.", x: 40, y: 385, size: 18, weight: .medium)
    text("macOS 27 · Apple Silicon\nInstallation, sources et licences dans Documentation.", x: 40, y: 415, size: 12, color: secondary, width: 495)
    text("Créé par Squamifer · squamifer.fr", x: 40, y: 465, size: 11, weight: .medium, color: secondary)
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(scale == 1 ? "background.png" : "background@2x.png"))
}
