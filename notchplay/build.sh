#!/bin/sh
# Builds NotchPlay.app next to this script. Needs the Xcode command line tools.
set -eu
cd "$(dirname "$0")"
swift build -c release
bin="$(swift build -c release --show-bin-path)/NotchPlay"
app="NotchPlay.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$bin" "$app/Contents/MacOS/NotchPlay"
strip -S -x "$app/Contents/MacOS/NotchPlay"     # no debug information: it names folders of the build machine
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.tpoalos.notchplay</string>
<key>CFBundleName</key><string>NotchPlay</string>
<key>CFBundleExecutable</key><string>NotchPlay</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>NotchPlay asks Spotify or Music what is playing, and sends play, pause and skip.</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "built $(pwd)/$app"
