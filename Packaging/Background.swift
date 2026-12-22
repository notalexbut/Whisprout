import AppKit

// Only Finder draws the interactive installer and its localized name.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let width = 420, height = 238
let midX = CGFloat(width) / 2, midY = CGFloat(height - 100)

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    NSGradient(starting: NSColor(srgbRed: 0.97, green: 0.985, blue: 0.98, alpha: 1),
               ending: NSColor(srgbRed: 0.90, green: 0.965, blue: 0.94, alpha: 1))!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)
    // A quiet waveform frames the single installer icon.
    for side in [-1.0, 1.0] {
        for (index, bar) in [9, 20, 32, 17, 43, 26, 12, 19, 7].enumerated() {
            let x = midX + CGFloat(side) * CGFloat(90 + index * 11)
            let rect = NSRect(x: x - 2, y: midY - CGFloat(bar) / 2, width: 4, height: CGFloat(bar))
            NSColor(srgbRed: 0.03, green: 0.44, blue: 0.36, alpha: 0.22 - CGFloat(index) * 0.02).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    let file = scale == 1 ? "install.png" : "install@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(file))
}
