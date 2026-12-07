// Renders Resources/AppIcon.icns and pics/icon.png. Run from the project folder:
//   swiftc -module-cache-path "$HOME/may/app/swift-module-cache" scripts/make_icon.swift -o /tmp/make_icon && /tmp/make_icon
import AppKit

// A faded Q keycap turning into a bold K keycap: QWERTY with a K, keys remapped.
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    func rgb(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }
    // Points on a 100×100 grid (y up) inside the icon body.
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: s * (0.1 + 0.008 * x), y: s * (0.1 + 0.008 * y)) }
    func u(_ v: CGFloat) -> CGFloat { s * 0.008 * v }

    // macOS icon grid: ~10% margin, rounded square with a soft shadow.
    let rect = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let body = NSBezierPath(roundedRect: rect, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.shadowBlurRadius = s * 0.02
    shadow.set()
    NSColor.black.setFill(); body.fill()
    NSGraphicsContext.current?.restoreGraphicsState()
    NSGradient(colors: [rgb(0xFF9F43), rgb(0xF0507A)])!.draw(in: body, angle: -60)

    // A keycap: darker base (the key's side) under a lighter top face, with its letter.
    func keycap(center c: NSPoint, size: CGFloat, letter: String, alpha: CGFloat, ink: NSColor) {
        let w = u(size), lip = u(size * 0.11), r = u(size * 0.2)
        let base = NSRect(x: c.x - w / 2, y: c.y - w / 2 - lip, width: w, height: w)
        let top = NSRect(x: c.x - w / 2 + lip * 0.5, y: c.y - w / 2 + lip * 0.3, width: w - lip, height: w - lip * 0.8)
        NSGraphicsContext.current?.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = NSColor.black.withAlphaComponent(0.22 * alpha)
        sh.shadowOffset = NSSize(width: 0, height: -u(1.5))
        sh.shadowBlurRadius = u(3)
        sh.set()
        rgb(0xE9E4EE, alpha).setFill()
        NSBezierPath(roundedRect: base, xRadius: r, yRadius: r).fill()
        NSGraphicsContext.current?.restoreGraphicsState()
        NSGradient(colors: [rgb(0xFFFFFF, alpha), rgb(0xF6F2F8, alpha)])!
            .draw(in: NSBezierPath(roundedRect: top, xRadius: r * 0.85, yRadius: r * 0.85), angle: -90)
        let font = NSFont.systemFont(ofSize: u(size * 0.56), weight: .heavy)
        let str = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: ink])
        let b = str.size()
        str.draw(at: NSPoint(x: top.midX - b.width / 2, y: top.midY - b.height / 2 + u(size * 0.01)))
    }

    keycap(center: p(31, 69), size: 34, letter: "Q", alpha: 0.55, ink: rgb(0xF0507A, 0.6))
    keycap(center: p(62, 37), size: 50, letter: "K", alpha: 1, ink: rgb(0x3A2A4A))

    // Curved arrow from the Q key to the K key.
    let arrow = NSBezierPath()
    arrow.move(to: p(52, 76)); arrow.curve(to: p(80, 66), controlPoint1: p(66, 82), controlPoint2: p(78, 78))
    arrow.move(to: p(73, 70)); arrow.line(to: p(80, 65)); arrow.line(to: p(84, 73))
    arrow.lineWidth = u(4.5); arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor.white.withAlphaComponent(0.95).setStroke(); arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(256).write(to: root.appendingPathComponent("pics/icon.png"))
let out = root.appendingPathComponent("Resources/AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")
