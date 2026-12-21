import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x: CGFloat(pixels)/1024, y: CGFloat(pixels)/1024)
        let base = NSBezierPath(roundedRect: NSRect(x: 92,y: 92,width: 840,height: 840),
                                xRadius: 195, yRadius: 195)
        let gradient = NSGradient(starting: NSColor(srgbRed: 0.015, green: 0.31, blue: 0.29, alpha: 1),
                                  ending: NSColor(srgbRed: 0.12, green: 0.68, blue: 0.51, alpha: 1))!
        gradient.draw(in: base, angle: 70)
        NSColor.white.setFill()
        for (index,height) in [128,286,418,244,130].enumerated() {
            let rect = NSRect(x: 243 + 116 * index, y: 466 - height/2, width: 74, height: height)
            NSBezierPath(roundedRect: rect, xRadius: 37,yRadius: 37).fill()
        }
        let leaf = NSBezierPath()
        leaf.move(to: NSPoint(x: 586,y: 644))
        leaf.curve(to: NSPoint(x: 775,y: 790), controlPoint1: NSPoint(x: 594,y: 757),
                   controlPoint2: NSPoint(x: 672,y: 802))
        leaf.curve(to: NSPoint(x: 586,y: 644), controlPoint1: NSPoint(x: 760,y: 678),
                   controlPoint2: NSPoint(x: 690,y: 631))
        NSColor(srgbRed: 0.80, green: 0.99, blue: 0.56, alpha: 1).setFill()
        leaf.fill()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let url = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try bitmap.representation(using: .png,properties: [:])!.write(to: url)
    }
}
