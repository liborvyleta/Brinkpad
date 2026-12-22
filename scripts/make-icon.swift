// Draws the app icon. Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let output = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(px) / 1024)
    transform.concat()

    func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }

    NSGradient(starting: color(0x15323B), ending: color(0x2B6470))!
        .draw(in: rounded(100, 100, 824, 824, 186), angle: 90)
    // The trackpad, with one lit bar along each edge.
    color(0xF3EFE6).setFill()
    rounded(212, 282, 600, 460, 64).fill()
    let bars: [(CGFloat, CGFloat, CGFloat, CGFloat, Int)] = [
        (244, 392, 36, 240, 0xF2A83B), (744, 392, 36, 240, 0xE4572E),
        (372, 674, 280, 36, 0x7FB7BE), (372, 314, 280, 36, 0x2B6470),
    ]
    for (x, y, w, h, hex) in bars {
        color(hex).setFill()
        rounded(x, y, w, h, 18).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: URL(fileURLWithPath: "\(output)/icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: URL(fileURLWithPath: "\(output)/icon_\(size)x\(size)@2x.png"))
}
