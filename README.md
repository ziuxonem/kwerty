<p align="center"><img src="pics/icon.png" width="128" height="128" alt="Kwerty icon: a faded Q keycap turning into a bold K keycap"></p>

<h1 align="center">Kwerty</h1>

<p align="center"><em>Kwerty</em> is QWERTY with a K: your keyboard, rewritten your way.</p>

<p align="center">
<img src="pics/screenshot-light.png" width="760" alt="Kwerty's mappings window in light mode">
</p>

A small menu bar app for macOS that remaps keys. Turn any key, a single modifier key such as right ⌥, or a scroll of the mouse wheel into another key or key combo. A mapping can apply everywhere, in one app, or only when the front window's title contains some text, for example a website's name in your browser. It is pure Swift/SwiftUI with no third-party dependencies and no kernel extension.

## Features

### Remap keys
- **Any key to any key or combo.** For example F5 → ⌘R, or Q → ⌘1 in a video editor. Keys you hold down repeat as the new key, and Shift still works: Shift + a remapped key sends Shift + the new key.
- **Single modifier keys.** Right ⌥, right ⌘, left ⌃, fn and the other modifiers can each become a normal key, for example right ⌥ → Fwd Delete. The modifier itself doesn't leak into the new key, and holding it repeats the new key at your system's key-repeat speed.
- **Mouse wheel.** Scroll Up, Down, Left and Right can each become a key, for example Scroll Down → → to step through photos or video frames. Each notch of a regular wheel sends one press; a smooth-scrolling wheel sends one press per line's worth. Trackpads and Magic Mouse always scroll normally.
- **Shortcuts stay intact.** Keys pressed with ⌘, ⌃ or ⌥ are left alone, so ⌘A, ⌘-scroll zoom and the like still work.
- **Works where it matters.** Kwerty sends real key events, so apps that read the typed character (Qt apps such as Avidemux, for example) get the new key, not the old one.

### Where a mapping applies
- **All apps, or one app.** Pick from the running apps, or choose any app in Applications.
- **By window title.** "Window Title Contains" limits a mapping to windows whose title contains that text, ignoring case. In a browser the title is the page's title, so `YouTube` or `Gmail` targets one site. Title mappings work in every app.
- **The most specific mapping wins:** app + title, then title in any app, then the app, then All Apps.

### Window
- **Compact, no title bar.** The list reaches the top edge, the traffic lights share the header row with the filter field and buttons, and the window follows light and dark mode.
- **Click a key cell, then press a key**, a combo, or scroll the wheel over it. Adding a mapping (+ or ⌘N) asks for its key right away.
- **Turn mappings on and off** with their checkboxes, or pause everything with the pause button or the menu bar icon.
- **Filter** the list by key, app or title (⌘F, Esc clears). Remove a mapping with the × that appears on hover; ⌘Z brings it back.

### Menu bar
- **Click** the keyboard icon for Edit Mappings… and Enabled. The icon is outlined while Kwerty is paused.
- No Dock icon while the window is closed. At launch Kwerty stays in the menu bar; it opens its window only while it still lacks the Accessibility permission or has no mappings. Opening the app again (from Applications or Spotlight) also shows the window.
- **Open at Login** is in the window's ⋯ menu.

### Privacy
- Everything runs on your Mac. Kwerty reads the front window's title only when a title mapping could apply to the key you pressed, and keeps nothing.
- A debug log at `~/Library/Logs/Kwerty.log` is off by default. Turned on (⋯ → Write Debug Log), it records only remapped keys, the front app and the matched title text, never what you type otherwise.

## Keyboard shortcuts

| Action | Keys |
|---|---|
| Add a mapping | ⌘N |
| Filter mappings / clear the filter | ⌘F / Esc |
| Undo removing a mapping | ⌘Z |
| Close the window | ⌘W |

## Permissions

Kwerty needs **Accessibility** to see and change key presses. On first launch it asks for it: turn on Kwerty under System Settings → Privacy & Security → Accessibility. It starts working right away, without a relaunch. Until then the window's status line shows a link to the right page.

**Tip:** if you remap ⌥ and pressing it five times turns on Mouse Keys, turn off "Press the Option key five times to toggle Mouse Keys" in System Settings → Accessibility → Pointer Control → Mouse Keys options. macOS counts those presses before any app can change them.

## Download

Get the latest `Kwerty-<version>.zip` from [Releases](https://github.com/ziuxonem/kwerty/releases), unzip it and move `Kwerty.app` to Applications. Kwerty isn't notarized by Apple, so macOS blocks the first launch. To allow it, open System Settings → Privacy & Security and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Kwerty.app` once.

## Requirements

- macOS 14 or later
- Xcode command line tools (Swift 6 toolchain) to build it yourself

## Build

```sh
./build.sh
```

This builds Kwerty, installs it to `/Applications` (quitting the running copy first) and launches it. No app bundle is left in the project folder.

The build uses a shared Swift module cache at `~/may/app/swift-module-cache`, which is created if missing. Edit `build.sh` to put it somewhere else.

If a code-signing certificate named "Kwerty Local Signing" is in your login keychain, the app is signed with it. A stable signature keeps macOS's Accessibility permission across rebuilds. Otherwise the app is signed ad hoc, and macOS asks for the permission again after every build. To make such a certificate, open Keychain Access → Certificate Assistant → Create a Certificate…, enter that name and choose Certificate Type: Code Signing.

To make a release build, run `scripts/release.sh`. It builds one universal app for Apple silicon and Intel, signs it ad hoc and zips it to `.build/dist/Kwerty-<version>.zip`. The version comes from `Resources/Info.plist`.

The icon is drawn by `scripts/make_icon.swift`, which writes `Resources/AppIcon.icns` and `pics/icon.png`. The screenshots come from `scripts/screenshots.swift`, which renders the real window with demo mappings.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). You may use, change and share Kwerty for any non-commercial purpose. Commercial use is not permitted.
