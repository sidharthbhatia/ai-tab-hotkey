// Draws the app icon and writes AppIcon.icns. Run: swift make-icon.swift
import Cocoa

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func png(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    // Background tile, with the usual macOS margin.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(0x4F46E5), ending: color(0x8B7CF6))!.draw(in: tile, angle: 90)

    // Terminal window: a new tab sticking up from its body.
    color(0x15161E).setFill()
    NSBezierPath(roundedRect: NSRect(x: 212, y: 620, width: 270, height: 140), xRadius: 40, yRadius: 40).fill()
    NSBezierPath(roundedRect: NSRect(x: 212, y: 264, width: 600, height: 430), xRadius: 56, yRadius: 56).fill()
    color(0x3A3C4E).setFill()
    NSBezierPath(roundedRect: NSRect(x: 502, y: 718, width: 190, height: 24), xRadius: 12, yRadius: 12).fill()

    // Prompt: > _
    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: 320, y: 570))
    chevron.line(to: NSPoint(x: 440, y: 480))
    chevron.line(to: NSPoint(x: 320, y: 390))
    chevron.lineWidth = 58
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    color(0xFFFFFF).setStroke()
    chevron.stroke()
    color(0x5EF2B0).setFill()
    NSBezierPath(roundedRect: NSRect(x: 500, y: 362, width: 200, height: 58), xRadius: 29, yRadius: 29).fill()

    NSGraphicsContext.current?.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
