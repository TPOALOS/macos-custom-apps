#!/bin/sh
# scripts/build.sh <folder> [dmg]   builds the app in that folder, and a DMG if asked. Needs the Xcode command line tools.
#
# SIGN_ID="Developer ID Application: ..."   signs with that identity instead of ad hoc
# NOTARY_PROFILE=name                       also has Apple notarise the DMG (xcrun notarytool store-credentials name)
set -eu
dmg="${2:-}"
cd "$(dirname "$0")/../$1"
plist() { /usr/libexec/PlistBuddy -c "Print $1" Info.plist; }
name="$(plist CFBundleName)"
id="${SIGN_ID:--}"
swift build -c release
app="$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
if [ -d Resources ]; then cp -R Resources/. "$app/Contents/Resources/"; fi
cp "$(swift build -c release --show-bin-path)/$name" "$app/Contents/MacOS/$name"
strip -S -x "$app/Contents/MacOS/$name"     # no debug information: it names folders of the build machine
cp Info.plist "$app/Contents/Info.plist"
# The hardened runtime: no foreign code in the app, and only what entitlements.plist names.
set -- --force --options runtime --sign "$id"
if [ "$id" = - ]; then set -- "$@" --timestamp=none; else set -- "$@" --timestamp; fi
if [ -f entitlements.plist ]; then set -- "$@" --entitlements entitlements.plist; fi
codesign "$@" "$app"
codesign --verify --strict "$app"
echo "built $app"
if [ "$dmg" = dmg ]; then
    version="$(plist CFBundleShortVersionString)"
    file="$name-$version.dmg"
    stage="$(mktemp -d)"
    ditto "$app" "$stage/$app"
    ln -s /Applications "$stage/Applications"
    hdiutil create -quiet -ov -volname "$name $version" -srcfolder "$stage" -format UDZO "$file"
    rm -r "$stage"
    if [ "$id" != - ]; then codesign --force --timestamp --sign "$id" "$file"; fi
    if [ -n "${NOTARY_PROFILE:-}" ]; then
        xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$file"
    fi
    echo "built $file"
fi
