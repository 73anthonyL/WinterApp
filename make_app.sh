#!/bin/zsh
# Package WinterApp into a double-clickable Mac app + a zip ready for GitHub Releases.
# Usage: zsh make_app.sh [version]        e.g.  zsh make_app.sh 1.0
set -e
cd "$(dirname "$0")"

VERSION="${1:-1.0}"
APP="dist/WinterApp.app"
ZIP="dist/WinterApp-mac-v${VERSION}.zip"
BIN="$APP/Contents/MacOS/WinterApp"

echo "❄︎ Building WinterApp ${VERSION}…"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist/tmp

# 1. Universal binary: runs on both Apple silicon and Intel Macs.
#    (Recent toolchains can only build the Intel half for macOS 14 and later.)
if swiftc -O -target arm64-apple-macos12  WinterApp.swift -o dist/tmp/WinterApp-arm64  2>dist/tmp/arm64.log &&
   swiftc -O -target x86_64-apple-macos14 WinterApp.swift -o dist/tmp/WinterApp-x86_64 2>dist/tmp/x86_64.log; then
  lipo -create dist/tmp/WinterApp-arm64 dist/tmp/WinterApp-x86_64 -output "$BIN"
else
  echo "   Could not build for both processors, so this app will only run on $(uname -m) Macs"
  swiftc -O -target "$(uname -m)-apple-macos12" WinterApp.swift -o "$BIN"
fi

# 2. App icon (from assets/icon.png; redraw it with: swift tools/make_icon.swift)
ICONSET=dist/tmp/AppIcon.iconset
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) assets/icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# 3. Info.plist (LSUIElement = no Dock icon, it lives in the menu bar)
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>               <string>WinterApp</string>
  <key>CFBundleDisplayName</key>        <string>WinterApp</string>
  <key>CFBundleIdentifier</key>         <string>io.github.73anthonyl.winterapp</string>
  <key>CFBundleExecutable</key>         <string>WinterApp</string>
  <key>CFBundleIconFile</key>           <string>AppIcon</string>
  <key>CFBundlePackageType</key>        <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>${VERSION}</string>
  <key>CFBundleVersion</key>            <string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key>     <string>12.0</string>
  <key>LSMinimumSystemVersionByArchitecture</key>
  <dict>
    <key>x86_64</key>                   <string>14.0</string>
  </dict>
  <key>LSUIElement</key>                <true/>
  <key>NSHighResolutionCapable</key>    <true/>
</dict>
</plist>
PLIST

# 4. Ad-hoc signature (free; required for apps to run on Apple silicon)
codesign --force --deep --sign - "$APP"

# 5. Zip it for GitHub Releases (ditto keeps the app bundle intact)
ditto -c -k --keepParent "$APP" "$ZIP"
rm -rf dist/tmp

echo ""
echo "✅ Done!"
echo "   App: $APP   (double-click it, or move it to Applications)"
echo "   Zip: $ZIP   (upload this to GitHub Releases)"
