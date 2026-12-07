import AppKit
import SwiftUI

/// Lets the user drag the window from an otherwise empty header area.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }

    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Small icon button with a hover highlight, for the header row.
struct IconButton: View {
    let systemName: String
    let help: String
    var tint: Color? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(hovering ? Color.primary.opacity(0.1) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .foregroundStyle(tint ?? .secondary)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// Compact filter field: ⌘F focuses it, Esc clears it.
struct SearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let onEscape: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField("Filter", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused(focused)
                .onExitCommand(perform: onEscape)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.07)))
        .help("Filter mappings by key, app or title (⌘F, Esc clears)")
    }
}

// MARK: - Pop-up menus built from closures

struct MenuEntry {
    var title: String
    var image: NSImage? = nil
    var checked = false
    var action: (() -> Void)?      // nil = separator
    static let separator = MenuEntry(title: "")
}

private final class MenuHandler: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}

/// Shows a native menu at the mouse pointer. Unlike a SwiftUI Menu, items keep their app icons.
func popUpMenu(_ entries: [MenuEntry]) {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for e in entries {
        guard let action = e.action else { menu.addItem(.separator()); continue }
        let handler = MenuHandler(action)
        let item = NSMenuItem(title: e.title, action: #selector(MenuHandler.run), keyEquivalent: "")
        item.target = handler
        item.representedObject = handler   // keeps the handler alive while the menu is open
        item.image = e.image
        item.state = e.checked ? .on : .off
        menu.addItem(item)
    }
    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
}

func smallIcon(_ img: NSImage, size: CGFloat = 16) -> NSImage {
    let copy = img.copy() as! NSImage
    copy.size = NSSize(width: size, height: size)
    return copy
}

func appIcon(_ bundleID: String?) -> NSImage? {
    guard let id = bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
    return smallIcon(NSWorkspace.shared.icon(forFile: url.path))
}

func openAccessibilitySettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
}
