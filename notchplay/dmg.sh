#!/bin/sh
# Builds NotchPlay.app and puts it into a DMG.
set -eu
cd "$(dirname "$0")"
./build.sh
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' NotchPlay.app/Contents/Info.plist)"
stage="$(mktemp -d)"
ditto NotchPlay.app "$stage/NotchPlay.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname "NotchPlay $version" -srcfolder "$stage" -format UDZO "NotchPlay-$version.dmg"
rm -r "$stage"
echo "built $(pwd)/NotchPlay-$version.dmg"
