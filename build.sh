#!/bin/zsh
# Builds Todo.app into build.noindex/ (the .noindex suffix keeps Spotlight out of build output).
set -euo pipefail
cd "${0:A:h}"

BUILD=build.noindex
APP="$BUILD/Todo.app"

swift build -c release --scratch-path "$BUILD"
BIN="$(swift build -c release --scratch-path "$BUILD" --show-bin-path)/TodoApp"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Todo"
# Icon/AppIcon.icns comes from Icon/make-icon.swift; regenerate it there after changing the design.
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Todo</string>
    <key>CFBundleDisplayName</key><string>Todo</string>
    <key>CFBundleIdentifier</key><string>local.todo</string>
    <key>CFBundleExecutable</key><string>Todo</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"

echo "Built $PWD/$APP"
