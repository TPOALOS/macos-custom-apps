#!/bin/sh
# scripts/install.sh [folder]   builds an app on this Mac and puts it into /Applications (Combo when no folder is given).
#
# An app built here has never been downloaded, so macOS has no reason to warn about it. A downloaded DMG is warned about
# until the app is notarised by Apple, which needs a paid developer account.
set -eu
folder="${1:-combo}"
root="$(cd "$(dirname "$0")/.." && pwd)"
name="$(/usr/libexec/PlistBuddy -c 'Print CFBundleName' "$root/$folder/Info.plist")"
"$root/scripts/build.sh" "$folder"
if pgrep -xq "$name"; then
    echo "$name is running: quit it from its menu, then run this again."
    exit 1
fi
target="/Applications/$name.app"
rm -rf "$target"
ditto "$root/$folder/$name.app" "$target"
codesign --verify --strict "$target"
echo "installed $target"
