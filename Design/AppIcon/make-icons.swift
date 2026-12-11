// Generates the app icons from artwork.png — the user's house/tools/check
// artwork — into App/Assets.xcassets:
//   AppIcon      HomeLog (Release)
//   AppIcon-Dev  HomeLog Dev (Debug): the same, with an orange "DEV" band
//               in the DEV badge's color (Theme.warning, light).
// The artwork, white background included, is drawn inside the macOS icon
// shape (an 824-point rounded square on a 1024 canvas, with a soft shadow),
// since macOS boxes icons that fill the whole square.
//
// Run from the repository root after changing artwork.png:
//   swift Design/AppIcon/make-icons.swift
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let artworkURL = root.appendingPathComponent("Design/AppIcon/artwork.png")
let catalogURL = root.appendingPathComponent("App/Assets.xcassets")

guard let artwork = NSImage(contentsOf: artworkURL) else {
    fatalError("Can't read \(artworkURL.path)")
}

/// (point size, scale) pairs macOS asks for.
let sizes: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]

func render(pixels: Int, devBand: Bool) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    // Draw in 1024-unit coordinates whatever the output size.
    let unit = CGFloat(pixels) / 1024
    context.scaleBy(x: unit, y: unit)
    context.interpolationQuality = .high

    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

    // Soft shadow under the tile.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 24
    shadow.set()
    NSColor.white.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    // The artwork fills the tile, clipped to its rounded corners.
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    artwork.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1)

    if devBand {
        let band = NSRect(x: tile.minX, y: tile.minY, width: tile.width, height: 170)
        NSColor(srgbRed: 0xD9 / 255.0, green: 0x77 / 255.0, blue: 0x06 / 255.0, alpha: 1).setFill()
        band.fill()
        let label = NSAttributedString(string: "DEV", attributes: [
            .font: NSFont.systemFont(ofSize: 120, weight: .heavy),
            .foregroundColor: NSColor.white,
            .kern: 12,
        ])
        let labelSize = label.size()
        label.draw(at: NSPoint(x: band.midX - labelSize.width / 2, y: band.midY - labelSize.height / 2))
    }
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func writeIconSet(named name: String, devBand: Bool) throws {
    let folder = catalogURL.appendingPathComponent("\(name).appiconset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var images: [[String: String]] = []
    for (points, scale) in sizes {
        let filename = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(pixels: points * scale, devBand: devBand).write(to: folder.appendingPathComponent(filename))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": filename])
    }
    let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    try json.write(to: folder.appendingPathComponent("Contents.json"))
}

try FileManager.default.createDirectory(at: catalogURL, withIntermediateDirectories: true)
let catalogContents = #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
try Data(catalogContents.utf8).write(to: catalogURL.appendingPathComponent("Contents.json"))
try writeIconSet(named: "AppIcon", devBand: false)
try writeIconSet(named: "AppIcon-Dev", devBand: true)
print("Wrote AppIcon and AppIcon-Dev to \(catalogURL.path)")
