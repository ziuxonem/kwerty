// Renders pics/screenshot-{light,dark}.png from the real ContentView with demo mappings
// (never your own). Run from the project folder:
//   swiftc -module-cache-path "$HOME/may/app/swift-module-cache" -o /tmp/screenshots \
//     Sources/Kwerty/{Keys,Rules,Engine,KeyField,Chrome,ContentView}.swift scripts/screenshots.swift \
//     && /tmp/screenshots pics/screenshot && defaults delete screenshots
import AppKit
import SwiftUI

@main
enum Screenshots {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        func r(_ from: Int64, _ to: Int64, _ mods: UInt64? = nil, _ id: String? = nil, _ name: String? = nil, _ title: String? = nil, off: Bool? = nil) -> Rule {
            Rule(from: from, to: to, toMods: mods, bundleID: id, appName: name, title: title, off: off)
        }
        let cmd = CGEventFlags.maskCommand.rawValue, ctrl = CGEventFlags.maskControl.rawValue
        RuleStore.shared.rules = [
            r(61, 117),                                                     // Right ⌥ → Fwd Delete
            r(scrollDown, 124, nil, "com.apple.Preview", "Preview"),        // Scroll Down → →
            r(scrollUp, 123, nil, "com.apple.Preview", "Preview"),          // Scroll Up → ←
            r(40, 49, nil, "org.mozilla.firefox", "Firefox", "YouTube"),    // K → Space on YouTube
            r(96, 15, cmd),                                                 // F5 → ⌘R
            r(54, 49, ctrl, off: true),                                     // Right ⌘ → ⌃Space (off)
        ]
        AppState.shared.trusted = true
        for dark in [false, true] {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 250), styleMask: [.borderless], backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            w.contentView = NSHostingView(rootView: ContentView().background(Color(nsColor: .windowBackgroundColor)))
            w.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            let v = w.contentView!
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: rep)
            // Traffic lights, which the borderless render leaves out.
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            for (i, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
                NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1).setFill()
                let cx = 20 + CGFloat(i) * 20, cy = rep.size.height - 15
                NSBezierPath(ovalIn: NSRect(x: cx - 6, y: cy - 6, width: 12, height: 12)).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + (dark ? "-dark.png" : "-light.png")))
            w.close()
        }
    }
}
