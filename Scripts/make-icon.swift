// Renders the app icon from the same SF Symbol the menu bar uses, so the
// Finder icon, the alert icon and the status item all carry one glyph.
//
// Usage: swift Scripts/make-icon.swift <output.iconset>

import AppKit

let outputDirectory = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "build/TodoMemo.iconset"

let canvas: CGFloat = 1024
// Apple's macOS icon template: an 824pt tile centred in the 1024 canvas, with a
// corner radius of 185.4pt (0.225 of the tile). Matching these numbers is what
// makes the icon sit correctly next to system icons.
let inset: CGFloat = 100
let tileRect = NSRect(x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
let cornerRadius = tileRect.width * 0.225

func renderIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: canvas, height: canvas))
    image.lockFocus()
    defer { image.unlockFocus() }

    guard let context = NSGraphicsContext.current?.cgContext else { return image }

    // Tile with a soft vertical gradient.
    let tile = NSBezierPath(roundedRect: tileRect, xRadius: cornerRadius, yRadius: cornerRadius)
    context.saveGState()
    tile.addClip()
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.35, green: 0.55, blue: 0.98, alpha: 1),
        NSColor(srgbRed: 0.20, green: 0.33, blue: 0.82, alpha: 1),
    ])
    gradient?.draw(in: tileRect, angle: -90)
    context.restoreGState()

    // Faint inner highlight along the top edge, as system icons have.
    context.saveGState()
    tile.addClip()
    NSColor.white.withAlphaComponent(0.18).setFill()
    NSRect(x: tileRect.minX, y: tileRect.midY, width: tileRect.width, height: tileRect.height / 2).fill()
    context.restoreGState()

    // The checklist glyph, white, optically centred.
    let symbolPointSize = tileRect.height * 0.62
    let configuration = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .medium)
    if let glyph = NSImage(systemSymbolName: "checklist", accessibilityDescription: "TodoMemo")?
        .withSymbolConfiguration(configuration) {
        glyph.isTemplate = false
        let glyphSize = glyph.size
        let scale = min(
            (tileRect.width * 0.72) / glyphSize.width,
            (tileRect.height * 0.72) / glyphSize.height
        )
        let drawSize = NSSize(width: glyphSize.width * scale, height: glyphSize.height * scale)
        let drawOrigin = NSPoint(
            x: tileRect.midX - drawSize.width / 2,
            y: tileRect.midY - drawSize.height / 2
        )

        // Draw the symbol into a mask, then fill it white: symbol images carry
        // their own colour which would not survive the tinting reliably.
        let glyphImage = NSImage(size: drawSize, flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            glyph.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
        glyphImage.draw(in: NSRect(origin: drawOrigin, size: drawSize))
    }
    return image
}

func pngData(_ image: NSImage, size: CGFloat) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])
}

let master = renderIcon()
try? FileManager.default.createDirectory(
    atPath: outputDirectory, withIntermediateDirectories: true
)

// Iconset names required by `iconutil`.
let variants: [(name: String, size: CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

for variant in variants {
    guard let data = pngData(master, size: variant.size) else {
        FileHandle.standardError.write(Data("failed to render \(variant.name)\n".utf8))
        exit(1)
    }
    let path = "\(outputDirectory)/\(variant.name).png"
    try data.write(to: URL(fileURLWithPath: path))
}

// The 1024 png doubles as the "About" image and the alert icon fallback.
if let data = pngData(master, size: canvas) {
    try data.write(to: URL(fileURLWithPath: "\(outputDirectory)/../TodoMemo-1024.png"))
}
print("icon rendered into \(outputDirectory)")
