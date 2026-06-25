#!/bin/bash
set -e

APP_NAME="Claude Usage"
BUNDLE_ID="com.viktor.claude-usage-bar"
VERSION="2.0.0"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DEST="$SCRIPT_DIR/dist/${APP_NAME}.app"
BINARY=".build/release/ClaudeUsage"

echo "Building Swift release binary..."
cd "$SCRIPT_DIR"
swift build -c release

echo "Bundling ${APP_NAME}.app..."
rm -rf "$DEST"
mkdir -p "$DEST/Contents/MacOS"
mkdir -p "$DEST/Contents/Resources"

cp "$BINARY" "$DEST/Contents/MacOS/ClaudeUsage"

cat > "$DEST/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>              <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>       <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>        <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>           <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleExecutable</key>        <string>ClaudeUsage</string>
    <key>CFBundlePackageType</key>       <string>APPL</string>
    <key>NSPrincipalClass</key>          <string>NSApplication</string>
    <key>LSUIElement</key>               <true/>
    <key>NSHighResolutionCapable</key>   <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key><false/>
    </dict>
</dict>
</plist>
PLIST

echo "Signing (ad-hoc)..."
codesign --sign - --force --deep "$DEST"

echo "Installing to /Applications/..."
rm -rf "/Applications/${APP_NAME}.app"
cp -R "$DEST" "/Applications/"

echo "Done: /Applications/${APP_NAME}.app"
