#!/bin/sh
# Runs the tests. With only the command line tools installed, the Testing framework is not on the default search path.
set -eu
cd "$(dirname "$0")"
dev="/Library/Developer/CommandLineTools/Library/Developer"
if [ "$(xcode-select -p)" = "/Library/Developer/CommandLineTools" ] && [ -d "$dev/Frameworks/Testing.framework" ]; then
    swift test -Xswiftc -F -Xswiftc "$dev/Frameworks" -Xlinker -F -Xlinker "$dev/Frameworks" \
        -Xlinker -rpath -Xlinker "$dev/Frameworks" -Xlinker -rpath -Xlinker "$dev/usr/lib"
else
    swift test
fi
