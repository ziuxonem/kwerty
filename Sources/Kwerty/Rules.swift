import AppKit

// MARK: - Model

struct Rule: Codable, Identifiable, Equatable {
    var id = UUID()                // for the list only, not saved
    var from: Int64 = -1           // virtual key code or scroll direction, -1 = unset
    var to: Int64 = -1
    var toMods: UInt64? = nil      // ⇧⌃⌥⌘ added to the target key (CGEventFlags bits)
    var bundleID: String? = nil    // nil = all apps
    var appName: String? = nil
    var title: String? = nil       // only when the front window's title contains this (case-insensitive)
    var off: Bool? = nil           // switched off in the list

    enum CodingKeys: String, CodingKey { case from, to, toMods, bundleID, appName, title, off }

    var isOn: Bool { from >= 0 && to >= 0 && off != true }
    var titleText: String? {
        let t = (title ?? "").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    var summary: String { "\(comboName(from, 0)) → \(comboName(to, toMods ?? 0))" }

    func matches(_ filter: String) -> Bool {
        [comboName(from, 0), comboName(to, toMods ?? 0), appName ?? "All Apps", title ?? ""]
            .contains { $0.localizedCaseInsensitiveContains(filter) }
    }
}

final class RuleStore: ObservableObject {
    static let shared = RuleStore()

    @Published var rules: [Rule] = [] {
        didSet { if rules != oldValue { save() } }
    }

    private init() {
        rules = Self.load()
    }

    /// Rules saved by this app, or else by KeyRemap (its earlier name, another bundle ID).
    private static func load() -> [Rule] {
        for defaults in [UserDefaults.standard, UserDefaults(suiteName: "local.keyremap")] {
            if let d = defaults?.data(forKey: "rules"),
               let r = try? JSONDecoder().decode([Rule].self, from: d) { return r }
        }
        return []
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(rules), forKey: "rules")
    }

    /// Most specific rule wins: app + title, then title in any app, then app, then "All Apps".
    /// The window title is only looked up when a title rule could apply to this key.
    func target(for code: Int64, app: String?) -> Rule? {
        if app == Bundle.main.bundleIdentifier { return nil }   // never remap while editing mappings
        let valid = rules.filter { $0.from == code && $0.isOn && ($0.bundleID == nil || $0.bundleID == app) }
        let titled = valid.filter { $0.titleText != nil }
        if !titled.isEmpty, let window = frontWindowTitle() {
            let hits = titled.filter { window.localizedCaseInsensitiveContains($0.titleText!) }
            if let r = hits.first(where: { $0.bundleID != nil }) ?? hits.first { return r }
        }
        let plain = valid.filter { $0.titleText == nil }
        return plain.first(where: { $0.bundleID != nil }) ?? plain.first
    }
}
