import AppKit

// Render the same mark for the app icon and the monochrome menu bar template.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let menuIcon = URL(fileURLWithPath: CommandLine.arguments[2])

func drawMark(in context: CGContext, rect: CGRect, accent: CGColor) {
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.minY)
    context.scaleBy(x: rect.width / 128, y: rect.height / 128)
    context.setFillColor(gray: 1, alpha: 1)
    for (x, y) in [(12.0, 12.0), (12, 68), (68, 12)] {
        let tile = CGRect(x: x, y: y, width: 48, height: 48)
        context.addPath(CGPath(roundedRect: tile, cornerWidth: 10, cornerHeight: 10, transform: nil))
    }
    context.fillPath()
    context.setFillColor(accent)
    let accentTile = CGRect(x: 76, y: 76, width: 40, height: 40)
    context.addPath(CGPath(roundedRect: accentTile, cornerWidth: 10, cornerHeight: 10, transform: nil))
    context.fillPath()
    context.restoreGState()
}

var page = CGRect(x: 0, y: 0, width: 18, height: 18)
let pdf = CGContext(menuIcon as CFURL, mediaBox: &page, nil)!
pdf.beginPDFPage(nil)
drawMark(in: pdf, rect: page, accent: CGColor(gray: 1, alpha: 1))
pdf.endPDFPage()
pdf.closePDF()

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (name, pixels) in [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    let tile = NSBezierPath(roundedRect: NSRect(x: 72, y: 72, width: 880, height: 880),
        xRadius: 200, yRadius: 200)
    NSGradient(starting: NSColor(srgbRed: 0.09, green: 0.16, blue: 0.32, alpha: 1),
        ending: NSColor(srgbRed: 0.17, green: 0.33, blue: 0.62, alpha: 1))!.draw(in: tile, angle: 60)
    drawMark(in: graphics.cgContext, rect: CGRect(x: 222, y: 222, width: 580, height: 580),
        accent: CGColor(red: 0.42, green: 0.90, blue: 0.82, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
}
