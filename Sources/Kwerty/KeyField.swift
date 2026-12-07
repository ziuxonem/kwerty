import AppKit
import SwiftUI

/// A key cell: click it, then press a key (or a combo, for target keys), or scroll the mouse
/// wheel over it (original keys only). Clicking elsewhere cancels.
struct KeyField: View {
    let code: Int64
    let mods: UInt64
    let allowMods: Bool               // target keys may be combos like ⌃Page Up
    var startListening = false        // a freshly added row asks for its key right away
    let onChange: (Int64, UInt64) -> Void

    @State private var listening = false
    @State private var hovering = false

    var body: some View {
        Text(listening ? (allowMods ? "Press key or combo…" : "Press key or scroll…") : comboName(code, mods))
            .font(.system(size: 12, weight: code < 0 || listening ? .regular : .medium))
            .foregroundStyle(code < 0 || listening ? Color.secondary : Color.primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(
                listening ? Color.accentColor.opacity(0.14) : Color.primary.opacity(hovering ? 0.10 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(listening ? Color.accentColor : .clear, lineWidth: 1))
            .overlay {
                if listening {
                    KeyCatcher(allowMods: allowMods,
                               onKey: { c, m in listening = false; onChange(c, m) },
                               onCancel: { listening = false })
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { listening = true }
            .onHover { hovering = $0 }
            .onChange(of: listening) { _, on in AppState.shared.recordingCount += on ? 1 : -1 }
            .onAppear { if startListening { listening = true } }
            .onDisappear { if listening { AppState.shared.recordingCount -= 1 } }
            .help(allowMods ? "Click, then press the key or combo to send"
                            : "Click, then press a key (modifier keys like right ⌥ work too) or scroll the mouse wheel over it")
    }
}

/// Invisible first responder that captures the next key, modifier key or scroll.
private struct KeyCatcher: NSViewRepresentable {
    let allowMods: Bool
    let onKey: (Int64, UInt64) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ v: CatcherView, context: Context) {
        v.allowMods = allowMods
        v.onKey = onKey
        v.onCancel = onCancel
    }
}

final class CatcherView: NSView {
    var allowMods = false
    var onKey: (Int64, UInt64) -> Void = { _, _ in }
    var onCancel: () -> Void = {}
    private var done = false

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let self, let w = self.window else { return }
            w.makeFirstResponder(self)
        }
    }

    private func finish(_ code: Int64, _ mods: UInt64) {
        guard !done else { return }
        done = true
        onKey(code, mods)
    }

    override func keyDown(with e: NSEvent) {
        finish(Int64(e.keyCode), allowMods ? UInt64(e.modifierFlags.rawValue) & modifierMask : 0)
    }

    // ⌘-combos arrive here instead of keyDown.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        guard window?.firstResponder === self, e.type == .keyDown else { return false }
        keyDown(with: e)
        return true
    }

    // Modifier keys (e.g. right ⌥) only send flagsChanged. Accept them as the original key;
    // for target keys they are part of the combo being built, so keep listening.
    override func flagsChanged(with e: NSEvent) {
        guard !allowMods, let m = modifierKeys[Int64(e.keyCode)],
              UInt64(e.modifierFlags.rawValue) & m.device != 0 else { return }
        finish(Int64(e.keyCode), 0)
    }

    // Original key may be a scroll direction (mouse wheel only; trackpads report gesture phases).
    override func scrollWheel(with e: NSEvent) {
        guard !allowMods, e.phase.isEmpty, e.momentumPhase.isEmpty,
              e.scrollingDeltaX != 0 || e.scrollingDeltaY != 0 else { return }
        let sign: CGFloat = e.isDirectionInvertedFromDevice ? -1 : 1
        let dx = e.scrollingDeltaX * sign, dy = e.scrollingDeltaY * sign
        finish(abs(dy) >= abs(dx) ? (dy > 0 ? scrollUp : scrollDown) : (dx > 0 ? scrollLeft : scrollRight), 0)
    }

    override func mouseDown(with event: NSEvent) {}   // clicking the cell again keeps listening

    override func resignFirstResponder() -> Bool {
        if !done {
            done = true
            DispatchQueue.main.async { [onCancel] in onCancel() }
        }
        return true
    }
}
