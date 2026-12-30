#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
app="${1:-.build/光迹.app}"
if [[ "$app" == --release ]]; then
    # Stage in an empty directory. Never include files from a local installation.
    stage=$(mktemp -d .build/release.XXXXXX)
    app="$stage/光迹.app"
fi
mkdir -p "$app/Contents/"{MacOS,Resources}
if [[ ! -s .build/Glow.icns || Tools/Icon.swift -nt .build/Glow.icns ]]; then
    xcrun swiftc Tools/Icon.swift -module-cache-path .build/ModuleCache -o .build/makeIcon
    .build/makeIcon .build/Glow.iconset
    iconutil -c icns .build/Glow.iconset -o .build/Glow.icns
fi
cp .build/Glow.icns "$app/Contents/Resources/Glow.icns"
plutil -lint Info.plist
cp Info.plist "$app/Contents/Info.plist"
binary="$app/Contents/MacOS/Glow"
compile() {
    xcrun swiftc -swift-version 6 -target "$1-apple-macosx14.0" -module-cache-path .build/ModuleCache \
        -parse-as-library -O -whole-module-optimization Sources/*.swift -o "$2"
}
if [[ "${1:-}" == --release ]]; then
    compile arm64 "$stage/arm64"
    compile x86_64 "$stage/x86_64"
    xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$binary"
    xcrun lipo "$binary" -verify_arch arm64 x86_64
else
    compile "$(uname -m)" "$binary"
fi
codesign --force --sign - --timestamp=none --options runtime "$app"
codesign --verify --all-architectures --strict --verbose=2 "$app"
echo "Built $app"
if [[ "${1:-}" == --release ]]; then
    # Mark the bundle name as UTF-8 for third-party ZIP readers as well as Finder.
    (cd "$stage" && /usr/bin/python3 -m zipfile -c Glow-macOS.zip 光迹.app)
    mv "$stage/Glow-macOS.zip" .build/Glow-macOS.zip
    shasum -a 256 .build/Glow-macOS.zip
fi
