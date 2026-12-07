import AppKit
import ApplicationServices
import ServiceManagement

// MARK: - App state

final class AppState: ObservableObject {
    static let shared = AppState()
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }
    @Published var debugLog: Bool { didSet { defaults.set(debugLog, forKey: "debugLog") } }
    @Published var trusted = AXIsProcessTrusted()
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled

    /// Key fields currently waiting for a key; remapping pauses while any is.
    var recordingCount = 0 { didSet { recordingCount = max(0, recordingCount) } }
    var recording: Bool { recordingCount > 0 }

    private init() {
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true
        debugLog = defaults.bool(forKey: "debugLog")
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            dlog("open at login: \(error.localizedDescription)")
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Debug log (~/Library/Logs/Kwerty.log, off by default; only remapped keys are logged)

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Kwerty.log")

func dlog(_ msg: @autoclosure () -> String) {
    guard AppState.shared.debugLog else { return }
    let line = "\(Date()) \(msg())\n"
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(to: logURL, atomically: true, encoding: .utf8)
    }
}

// MARK: - Front app and window

var frontApp: String? = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
var frontPID: pid_t? = NSWorkspace.shared.frontmostApplication?.processIdentifier

/// Title of the front app's focused window, via Accessibility (e.g. Firefox: "Inbox – Gmail — Mozilla Firefox").
/// Short timeout so a busy app can't stall the event tap.
func frontWindowTitle() -> String? {
    guard let pid = frontPID else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.05)
    var win: CFTypeRef?, title: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &win) == .success,
          let w = win, CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
    let window = w as! AXUIElement
    AXUIElementSetMessagingTimeout(window, 0.05)
    guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success else { return nil }
    return title as? String
}

// MARK: - Event tap

var held: [Int64: Rule] = [:]      // physical key -> rule used, while pressed
var tap: CFMachPort?

private var store: RuleStore { RuleStore.shared }
private var state: AppState { AppState.shared }

/// Build a fresh event for the target key. Only changing the key code isn't enough:
/// the event would still carry the original character ("a"), which Qt apps such as
/// Avidemux read. A newly created event gets the right character and the fn/numpad
/// flags for arrows, page up etc. The autorepeat field is copied, so holding the key
/// produces repeated target-key events, exactly like holding the real key.
func remap(_ event: CGEvent, _ type: CGEventType, _ rule: Rule, down: Bool? = nil) -> Unmanaged<CGEvent> {
    let isDown = down ?? (type == .keyDown)
    guard let e = CGEvent(keyboardEventSource: CGEventSource(event: event),
                          virtualKey: CGKeyCode(rule.to), keyDown: isDown) else {
        return Unmanaged.passUnretained(event)
    }
    let userMods = event.flags.rawValue & modifierMask        // e.g. Shift held by the user
    var flags = e.flags.rawValue | userMods
    // A remapped modifier (e.g. right ⌥) must not leak into the target key: ⌥ + Fwd Delete deletes a word.
    // The new event inherits the live modifier state from its source, so strip it from the final flags.
    if let m = modifierKeys[rule.from] {
        flags &= ~m.device
        if !otherHeld(m.generic, flags: flags, except: rule.from) { flags &= ~m.generic }
    }
    e.flags = CGEventFlags(rawValue: flags | (rule.toMods ?? 0))
    e.setIntegerValueField(.keyboardEventAutorepeat, value: event.getIntegerValueField(.keyboardEventAutorepeat))
    e.timestamp = event.timestamp
    dlog("\(isDown ? "down" : "up") \(keyName(rule.from)) -> \(comboName(rule.to, rule.toMods ?? 0)) flags=0x\(String(e.flags.rawValue, radix: 16)) app=\(frontApp ?? "?")\(rule.titleText.map { " title~\"\($0)\"" } ?? "")")
    return Unmanaged.passRetained(e)  // the system releases the returned event
}

/// True if another physical key with the same generic modifier (e.g. left ⌥ while right ⌥ is remapped) is down.
func otherHeld(_ generic: UInt64, flags: UInt64, except code: Int64) -> Bool {
    modifierKeys.contains { $0.key != code && $0.value.generic == generic && $0.value.device != generic && flags & $0.value.device != 0 }
}

// Modifier keys never autorepeat, so repeat the target key ourselves while one is held.
let syntheticMarker: Int64 = 0x4B57_5254   // "KWRT" in eventSourceUserData marks our own posted events
var repeatTimer: Timer?

func startRepeat(_ rule: Rule, flags: CGEventFlags) {
    repeatTimer?.invalidate()
    repeatTimer = Timer.scheduledTimer(withTimeInterval: NSEvent.keyRepeatDelay, repeats: false) { _ in
        repeatTimer = Timer.scheduledTimer(withTimeInterval: NSEvent.keyRepeatInterval, repeats: true) { _ in
            guard let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(rule.to), keyDown: true) else { return }
            e.flags = CGEventFlags(rawValue: e.flags.rawValue | flags.rawValue)
            e.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
            e.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
            e.post(tap: .cgSessionEventTap)
        }
    }
}

func stopRepeat() { repeatTimer?.invalidate(); repeatTimer = nil }

// MARK: Scroll wheel -> key presses

var scrollAccum = (v: 0.0, h: 0.0)   // smooth-scrolling mice: distance not yet turned into presses

/// Physical scroll steps in an event: (vertical, horizontal), positive = up / left.
/// Returns nil for trackpads and Magic Mouse (they report gesture phases), which always scroll normally.
func scrollSteps(_ event: CGEvent) -> (v: Int, h: Int)? {
    if event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0
        || event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return nil }
    let inverted = NSEvent(cgEvent: event)?.isDirectionInvertedFromDevice == true ? -1.0 : 1.0
    if event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 {
        // Classic notched wheel: one event per notch -> one press, whatever the acceleration.
        let v = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)) * inverted
        let h = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis2)) * inverted
        return (v > 0 ? 1 : (v < 0 ? -1 : 0), h > 0 ? 1 : (h < 0 ? -1 : 0))
    }
    // Smooth / free-spinning wheel: add up the distance, one press per line's worth.
    scrollAccum.v += event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) * inverted
    scrollAccum.h += event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2) * inverted
    let v = Int(scrollAccum.v), h = Int(scrollAccum.h)
    scrollAccum.v -= Double(v); scrollAccum.h -= Double(h)
    return (v, h)
}

func postKey(_ rule: Rule, flags: UInt64, down: Bool) {
    guard let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(rule.to), keyDown: down) else { return }
    e.flags = CGEventFlags(rawValue: e.flags.rawValue | flags | (rule.toMods ?? 0))
    e.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
    e.post(tap: .cgSessionEventTap)
}

/// Turn mapped scroll directions into taps of the target key and swallow the scroll.
/// Directions without a rule (or ⌘/⌃/⌥ held, e.g. ⌘-scroll zoom) scroll normally.
func handleScroll(_ event: CGEvent) -> Unmanaged<CGEvent>? {
    guard state.enabled, !state.recording,
          event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty,
          event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
          event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else {
        return Unmanaged.passUnretained(event)
    }
    // Only consume the event if one of its directions is mapped.
    let raw = (v: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
               h: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2))
    let inverted = NSEvent(cgEvent: event)?.isDirectionInvertedFromDevice == true ? -1.0 : 1.0
    var codes: [Int64] = []
    if raw.v != 0 { codes.append(raw.v * inverted > 0 ? scrollUp : scrollDown) }
    if raw.h != 0 { codes.append(raw.h * inverted > 0 ? scrollLeft : scrollRight) }
    let rules = codes.compactMap { c in store.target(for: c, app: frontApp).map { (c, $0) } }
    guard !rules.isEmpty, let steps = scrollSteps(event) else { return Unmanaged.passUnretained(event) }

    let userMods = event.flags.rawValue & modifierMask    // e.g. Shift
    for (code, rule) in rules {
        let n = abs((code == scrollUp || code == scrollDown) ? steps.v : steps.h)
        for _ in 0..<n {
            postKey(rule, flags: userMods, down: true)
            postKey(rule, flags: userMods, down: false)
        }
        if n > 0 {
            dlog("scroll \(keyName(code)) x\(n) -> \(comboName(rule.to, rule.toMods ?? 0)) app=\(frontApp ?? "?")\(rule.titleText.map { " title~\"\($0)\"" } ?? "")")
        }
    }
    return nil
}

// MARK: Modifier keys

/// A remapped modifier key: turn its flagsChanged press/release into target key down/up.
func handleModifier(_ event: CGEvent, code: Int64) -> Unmanaged<CGEvent>? {
    guard let m = modifierKeys[code] else { return Unmanaged.passUnretained(event) }
    let isDown = event.flags.rawValue & m.device != 0
    if !isDown, let r = held[code] {
        held[code] = nil
        stopRepeat()
        return remap(event, .keyUp, r, down: false)
    }
    guard isDown, held[code] == nil, state.enabled, !state.recording,
          let r = store.target(for: code, app: frontApp) else {
        return Unmanaged.passUnretained(event)
    }
    held[code] = r
    let out = remap(event, .keyDown, r, down: true)
    startRepeat(r, flags: out.takeUnretainedValue().flags)
    return out
}

// MARK: Tap

func tapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    if event.getIntegerValueField(.eventSourceUserData) == syntheticMarker {
        return Unmanaged.passUnretained(event)
    }
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    if type == .flagsChanged { return handleModifier(event, code: code) }
    if type == .scrollWheel { return handleScroll(event) }
    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

    // Key already held and remapped: keep repeats and the release consistent,
    // even if the front app or settings changed mid-press.
    if let r = held[code], type == .keyUp || isRepeat {
        if type == .keyUp { held[code] = nil }
        return remap(event, type, r)
    }
    guard type == .keyDown, state.enabled, !state.recording,
          event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty,  // keep ⌘A etc.
          let r = store.target(for: code, app: frontApp) else {
        return Unmanaged.passUnretained(event)
    }
    held[code] = r
    return remap(event, type, r)
}

@discardableResult
func startTap() -> Bool {
    let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
             | (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.scrollWheel.rawValue)
    guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                    options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                    callback: tapCallback, userInfo: nil) else {
        dlog("failed to create event tap")
        return false
    }
    tap = t
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0), .commonModes)
    CGEvent.tapEnable(tap: t, enable: true)
    dlog("event tap started")
    return true
}
