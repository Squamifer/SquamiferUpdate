// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
// Writes the layered Icon Composer document. Glass, highlights and refraction are rendered by macOS, which also
// derives the clear and tinted appearances: only colors and vector shapes are defined here.
//
// Usage, from the project directory: xcrun swift script/generate_icon.swift
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let icon = root.appendingPathComponent("SquamiferUpdate/Resources/App.icon")
let assets = icon.appendingPathComponent("Assets")
let preview = root.appendingPathComponent("design/Icon-preview.png")

// MARK: Shapes

/// One of the two arrows of the update cycle, around the origin; the other one is the same, turned over.
let arrow = "<path d=\"M-153.6 -10.7A154 154 0 0 1 103.0 -114.4\" fill=\"none\" stroke=\"#000\" stroke-width=\"40\" stroke-linecap=\"round\"/>"
    + "<path d=\"M65.4 -84.8L137.7 -61.6L148.5 -136.7Z\" stroke=\"#000\" stroke-width=\"24\" stroke-linejoin=\"round\"/>"
func disc(_ radius: Int) -> String { "<circle cx=\"512\" cy=\"512\" r=\"\(radius)\"/>" }
let shapes = [
    "Arrows": "<g transform=\"translate(512 512) scale(1.1)\">\(arrow)<g transform=\"rotate(180)\">\(arrow)</g></g>",
    "Core": disc(268),
    "Lens": disc(376),
    // Soft light below the lens. Its rim bends this light and gathers it into a bright ring.
    "Light": "<defs><radialGradient id=\"light\" gradientUnits=\"userSpaceOnUse\" cx=\"512\" cy=\"650\" r=\"400\"><stop offset=\"0.45\" stop-color=\"#46f0b8\" stop-opacity=\"0.78\"/><stop offset=\"1\" stop-color=\"#46f0b8\" stop-opacity=\"0\"/></radialGradient></defs><rect width=\"1024\" height=\"1024\" fill=\"url(#light)\"/>"
]

// MARK: Appearances

typealias JSON = [String: Any]
func color(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> String { "srgb:\(red),\(green),\(blue),\(alpha)" }
func gray(_ value: Double) -> String { color(value, value, value) }
func gradient(_ top: String, _ bottom: String) -> JSON { ["linear-gradient": [top, bottom]] }
func variants(_ standard: Any, dark: Any, tinted: Any? = nil) -> [JSON] {
    [["value": standard], ["appearance": "dark", "value": dark]] + (tinted.map { [["appearance": "tinted", "value": $0]] } ?? [])
}
func layer(_ name: String, _ appearance: JSON) -> JSON { ["name": name, "image-name": name + ".svg", "glass": true].merging(appearance) { $1 } }
func group(_ name: String, shadow: Double, translucency: Double?, _ layer: JSON, _ extra: JSON = [:]) -> JSON {
    ["name": name, "layers": [layer], "specular": true, "shadow": ["kind": "neutral", "opacity": shadow],
     "translucency": ["enabled": translucency != nil, "value": translucency ?? 0.3]].merging(extra) { $1 }
}
let document: JSON = [
    "fill-specializations": variants(gradient(color(0.11, 0.44, 0.60), color(0.02, 0.14, 0.27)),
                                     dark: gradient(color(0.11, 0.15, 0.18), color(0.02, 0.03, 0.04))),
    // Front to back.
    "groups": [
        group("Symbol", shadow: 0.3, translucency: nil, layer("Arrows", ["fill": ["solid": color(1, 1, 1)]])),
        // Tinted and clear appearances only keep brightness: a darker core lets the arrows stand out there.
        group("Core", shadow: 0.5, translucency: 0.35, layer("Core", ["fill-specializations": variants(
            gradient(color(0.22, 0.88, 0.60), color(0.01, 0.60, 0.45)), dark: gradient(color(0.16, 0.82, 0.55), color(0.01, 0.50, 0.38)),
            tinted: gradient(gray(0.40), gray(0.26)))])),
        group("Lens", shadow: 0.6, translucency: 0.6, layer("Lens", ["fill-specializations": variants(
            gradient(color(1, 1, 1, 0.60), color(0.35, 1, 0.78, 0.30)), dark: gradient(color(1, 1, 1, 0.40), color(0.35, 1, 0.78, 0.26)),
            tinted: gradient(color(1, 1, 1, 0.30), color(1, 1, 1, 0.10)))]),
              ["blur-material": 0, "refractivity": ["enabled": true, "depth": 0.5, "strength": 0.9]]),
        group("Light", shadow: 0, translucency: nil, layer("Light", ["glass": false]), ["specular": false])
    ],
    "supported-platforms": ["squares": "shared"]
]

// MARK: Output

try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
for (name, shape) in shapes {
    let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1024\" height=\"1024\" viewBox=\"0 0 1024 1024\">\(shape)</svg>\n"
    try Data(svg.utf8).write(to: assets.appendingPathComponent(name + ".svg"))
}
try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys]).write(to: icon.appendingPathComponent("icon.json"))

// Apple's own renderer, bundled with Xcode, produces the preview.
let find = Process(), output = Pipe()
find.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select"); find.arguments = ["-p"]; find.standardOutput = output
try find.run(); find.waitUntilExit()
let developer = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
let render = Process()
render.executableURL = URL(fileURLWithPath: developer).deletingLastPathComponent().appendingPathComponent("Applications/Icon Composer.app/Contents/Executables/ictool")
render.arguments = [icon.path, "--export-image", "--output-file", preview.path, "--platform", "macOS", "--rendition", "Default", "--width", "1024", "--height", "1024", "--scale", "1"]
render.standardOutput = FileHandle.nullDevice
try render.run(); render.waitUntilExit()
print(render.terminationStatus == 0 ? "Generated the icon document and its preview." : "Generated the icon document; the preview failed.")
