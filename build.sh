#!/bin/bash
# Builds Kwerty, installs it to /Applications (quitting the running copy) and launches it.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release -Xswiftc -module-cache-path -Xswiftc "$HOME/may/app/swift-module-cache"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Kwerty.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Kwerty "$APP/Contents/MacOS/Kwerty"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# A stable identity keeps macOS's Accessibility permission across rebuilds (ad hoc
# signatures change every build). Uses the first local signing certificate found in the
# login keychain ("MiniTray Local Signing" is the one this app was first signed with);
# falls back to ad hoc.
IDENTITY=""
for name in "Kwerty Local Signing" "MiniTray Local Signing"; do
    if security find-identity -p codesigning | grep -q "\"$name\""; then IDENTITY="$name"; break; fi
done
if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "warning: no local signing certificate; signing ad hoc (permission resets each build)"
    codesign --force --sign - "$APP"
fi

# Quit the running copy (also KeyRemap, the app's earlier name) and wait, or `open` fails with -600.
pkill -x Kwerty 2>/dev/null || true
pkill -x KeyRemap 2>/dev/null || true
while pgrep -x Kwerty >/dev/null || pgrep -x KeyRemap >/dev/null; do sleep 0.2; done
rm -rf /Applications/Kwerty.app /Applications/KeyRemap.app
cp -R "$APP" /Applications/Kwerty.app
echo "Installed /Applications/Kwerty.app"
open /Applications/Kwerty.app
