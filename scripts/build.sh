#!/bin/sh
# scripts/build.sh <folder> [dmg]   builds the app in that folder, and a DMG if asked. Needs the Xcode command line tools.
set -eu
cd "$(dirname "$0")/../$1"
plist() { /usr/libexec/PlistBuddy -c "Print $1" Info.plist; }
name="$(plist CFBundleName)"
swift build -c release
app="$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
if [ -d Resources ]; then cp -R Resources/. "$app/Contents/Resources/"; fi
cp "$(swift build -c release --show-bin-path)/$name" "$app/Contents/MacOS/$name"
strip -S -x "$app/Contents/MacOS/$name"     # no debug information: it names folders of the build machine
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "built $1/$app"
if [ "${2:-}" = dmg ]; then
    version="$(plist CFBundleShortVersionString)"
    stage="$(mktemp -d)"
    ditto "$app" "$stage/$app"
    ln -s /Applications "$stage/Applications"
    hdiutil create -quiet -ov -volname "$name $version" -srcfolder "$stage" -format UDZO "$name-$version.dmg"
    rm -r "$stage"
    echo "built $1/$name-$version.dmg"
fi
