import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Column widths shared by the header and the rows.
private enum Col {
    static let toggle: CGFloat = 16, from: CGFloat = 120, arrow: CGFloat = 12, to: CGFloat = 128, remove: CGFloat = 16
}

struct ContentView: View {
    @ObservedObject private var store = RuleStore.shared
    @ObservedObject private var state = AppState.shared
    @Environment(\.undoManager) private var undoManager
    @State private var filter = ""
    @FocusState private var searchFocused: Bool
    @State private var justAdded: UUID?
    @State private var notice: String?

    private var shown: [Rule] { filter.isEmpty ? store.rules : store.rules.filter { $0.matches(filter) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Separator()
            columnHeader
            Separator()
            list
            Separator()
            statusLine
        }
        .ignoresSafeArea()
        .frame(minWidth: 640, minHeight: 220)
        .background {
            // Keyboard shortcuts without visible buttons.
            Group {
                Button("") { searchFocused = true }.keyboardShortcut("f")
                Button("") { add() }.keyboardShortcut("n")
            }
            .opacity(0).frame(width: 0, height: 0).allowsHitTesting(false)
        }
    }

    // MARK: Header: traffic lights, name, filter, buttons

    private var header: some View {
        HStack(spacing: 2) {
            Color.clear.frame(width: 70)   // traffic lights
            Text("Kwerty")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            SearchField(text: $filter, focused: $searchFocused) { filter = ""; searchFocused = false }
                .frame(width: 170)
                .padding(.trailing, 4)
            IconButton(systemName: "plus", help: "Add mapping (⌘N)") { add() }
            IconButton(systemName: state.enabled ? "pause.circle" : "play.circle.fill",
                       help: state.enabled ? "Pause all mappings" : "Resume mappings",
                       tint: state.enabled ? nil : .orange) { state.enabled.toggle() }
            IconButton(systemName: "ellipsis.circle", help: "More") { moreMenu() }
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(WindowDragArea())
        .background(VisualEffect())
    }

    private func moreMenu() {
        popUpMenu([
            MenuEntry(title: "Open at Login", checked: state.openAtLogin) { state.setOpenAtLogin(!state.openAtLogin) },
            MenuEntry(title: "Write Debug Log", checked: state.debugLog) { state.debugLog.toggle() },
            MenuEntry(title: "Show Debug Log in Finder") {
                if FileManager.default.fileExists(atPath: logURL.path) {
                    NSWorkspace.shared.activateFileViewerSelecting([logURL])
                } else {
                    flash("No log yet: turn on Write Debug Log first")
                }
            },
            .separator,
            MenuEntry(title: "Accessibility Settings…") { openAccessibilitySettings() },
            .separator,
            MenuEntry(title: "Quit Kwerty") { NSApp.terminate(nil) },
        ])
    }

    // MARK: List

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: Col.toggle)
            Text("Key or Scroll").frame(width: Col.from, alignment: .leading)
            Color.clear.frame(width: Col.arrow)
            Text("Sends").frame(width: Col.to, alignment: .leading)
            Text("In App").frame(minWidth: 110, maxWidth: .infinity, alignment: .leading)
            Text("Window Title Contains").frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: Col.remove)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder private var list: some View {
        if store.rules.isEmpty {
            placeholder(icon: "keyboard", title: "No mappings yet",
                        text: "Click + to add one, then press the key to change and the key it should send.")
        } else if shown.isEmpty {
            placeholder(icon: "magnifyingglass", title: "No matches", text: "No mapping matches “\(filter)”.")
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                            RuleRow(rule: binding(r.id), striped: i % 2 == 1, startListening: r.id == justAdded) {
                                remove(r)
                            }
                            .id(r.id)
                        }
                    }
                }
                .onChange(of: justAdded) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    private func placeholder(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26, weight: .light)).foregroundStyle(.tertiary)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func binding(_ id: UUID) -> Binding<Rule> {
        Binding(
            get: { store.rules.first { $0.id == id } ?? Rule() },
            set: { new in
                if let i = store.rules.firstIndex(where: { $0.id == id }) { store.rules[i] = new }
            })
    }

    // MARK: Status line

    private var statusLine: some View {
        HStack(spacing: 6) {
            if !state.trusted {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Kwerty needs Accessibility permission to remap keys.")
                Button("Open Settings") { openAccessibilitySettings() }.buttonStyle(.link)
            } else if let notice {
                Text(notice)
                if notice.hasPrefix("Removed"), undoManager?.canUndo == true {
                    Button("Undo") { undoManager?.undo() }.buttonStyle(.link)
                }
            } else if !state.enabled {
                Image(systemName: "pause.circle.fill").foregroundStyle(.orange)
                Text("Paused: no keys are remapped.")
                Button("Resume") { state.enabled = true }.buttonStyle(.link)
            } else {
                let on = store.rules.filter(\.isOn).count, all = store.rules.count
                Circle().fill(on > 0 ? Color.green : Color.secondary).frame(width: 6, height: 6)
                Text(on == all ? "\(all) mapping\(all == 1 ? "" : "s") on" : "\(on) of \(all) mappings on")
            }
            Spacer(minLength: 8)
            Text("Click a key cell, then press a key, a combo, or scroll the wheel over it")
                .foregroundStyle(.tertiary)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.tail)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(VisualEffect())
    }

    // MARK: Actions

    private func add() {
        filter = ""
        let r = Rule()
        store.rules.append(r)
        justAdded = r.id
    }

    private func remove(_ r: Rule) {
        guard let i = store.rules.firstIndex(where: { $0.id == r.id }) else { return }
        store.rules.remove(at: i)
        registerUndo(reinserting: r, at: i)
        flash("Removed \(r.summary)")
    }

    private func registerUndo(reinserting r: Rule, at i: Int) {
        undoManager?.registerUndo(withTarget: store) { s in
            s.rules.insert(r, at: min(i, s.rules.count))
            notice = nil
        }
        undoManager?.setActionName("Remove Mapping")
    }

    private func flash(_ text: String) {
        notice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { if notice == text { notice = nil } }
    }
}

/// A 1pt hairline that follows light and dark mode (Divider can render too bright over vibrancy).
private struct Separator: View {
    var body: some View { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
}

// MARK: - Row

private struct RuleRow: View {
    @Binding var rule: Rule
    let striped: Bool
    let startListening: Bool
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(get: { rule.off != true }, set: { rule.off = $0 ? nil : true }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: Col.toggle)
                .help(rule.off == true ? "Turn this mapping on" : "Turn this mapping off")
            Group {
                KeyField(code: rule.from, mods: 0, allowMods: false, startListening: startListening) { c, _ in
                    rule.from = c
                }
                .frame(width: Col.from)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: Col.arrow)
                KeyField(code: rule.to, mods: rule.toMods ?? 0, allowMods: true) { c, m in
                    rule.to = c
                    rule.toMods = m == 0 ? nil : m
                }
                .frame(width: Col.to)
                AppPicker(rule: $rule)
                    .frame(minWidth: 110, maxWidth: .infinity, alignment: .leading)
                TextField("Any window", text: Binding(get: { rule.title ?? "" },
                                                      set: { rule.title = $0.isEmpty ? nil : $0 }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .frame(minWidth: 100, maxWidth: .infinity)
                    .help("Only when the front window's title contains this text (not case-sensitive), e.g. a site name in a browser")
            }
            .opacity(rule.off == true ? 0.45 : 1)
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .opacity(hovering ? 1 : 0)
            .frame(width: Col.remove)
            .help("Remove mapping (⌘Z undoes)")
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(striped ? Color.primary.opacity(0.035) : .clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

// MARK: - App picker

private struct AppPicker: View {
    @Binding var rule: Rule
    @State private var hovering = false

    var body: some View {
        Button(action: showMenu) {
            HStack(spacing: 5) {
                if let icon = appIcon(rule.bundleID) {
                    Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                } else {
                    Image(systemName: rule.bundleID == nil ? "square.grid.2x2" : "app.dashed")
                        .font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 14, height: 14)
                }
                Text(rule.bundleID == nil ? "All Apps" : (rule.appName ?? rule.bundleID!))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(hovering ? 0.10 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(rule.bundleID ?? "Applies in every app")
    }

    private func showMenu() {
        var entries = [MenuEntry(title: "All Apps", image: NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil),
                                 checked: rule.bundleID == nil) { rule.bundleID = nil; rule.appName = nil },
                       .separator]
        var apps: [(id: String, name: String)] = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap { a in a.bundleIdentifier.map { ($0, a.localizedName ?? $0) } }
        if let id = rule.bundleID, !apps.contains(where: { $0.id == id }) {
            apps.append((id, rule.appName ?? id))
        }
        var seen = Set<String>()
        apps = apps.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        for app in apps {
            entries.append(MenuEntry(title: app.name, image: appIcon(app.id), checked: app.id == rule.bundleID) {
                rule.bundleID = app.id; rule.appName = app.name
            })
        }
        entries += [.separator, MenuEntry(title: "Choose App…") { chooseApp() }]
        popUpMenu(entries)
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        rule.bundleID = id
        rule.appName = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
