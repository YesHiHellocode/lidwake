#!/bin/bash
# Postaví LidWake.app z main.swift. Nevyžaduje Xcode ani Developer ID.
set -euo pipefail
cd "$(dirname "$0")"

APP="LidWake.app"
BIN="lidwake-menu"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

echo "→ kompilujem…"
swiftc -O -swift-version 5 -o "$APP/Contents/MacOS/$BIN" main.swift -framework AppKit

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>            <string>LidWake</string>
	<key>CFBundleDisplayName</key>     <string>LidWake</string>
	<key>CFBundleIdentifier</key>      <string>io.github.yeshihellocode.lidwake.menu</string>
	<key>CFBundleExecutable</key>      <string>lidwake-menu</string>
	<key>CFBundlePackageType</key>     <string>APPL</string>
	<key>CFBundleShortVersionString</key> <string>1.1</string>
	<key>CFBundleVersion</key>         <string>2</string>
	<key>LSMinimumSystemVersion</key>  <string>13.0</string>
	<key>LSUIElement</key>             <true/>
	<key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST

plutil -lint "$APP/Contents/Info.plist" >/dev/null

xattr -cr "$APP"

echo "→ ad-hoc podpis (nemáme Developer ID, na osobné použitie stačí)…"
codesign --force --sign - --identifier io.github.yeshihellocode.lidwake.menu "$APP"
codesign --verify --verbose=1 "$APP" 2>&1 | sed 's/^/   /'

echo "✅ $APP hotová"
