#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-.build/光迹.app}"
mkdir -p "$app/Contents/"{MacOS,Resources} .build
opts=(-swift-version 6 -target "$(uname -m)-apple-macosx14.0" -module-cache-path .build/ModuleCache)
if [[ ! -s .build/Glow.icns || Tools/Icon.swift -nt .build/Glow.icns ]]; then
    xcrun swiftc Tools/Icon.swift -module-cache-path .build/ModuleCache -o .build/makeIcon
    .build/makeIcon .build/Glow.iconset
    iconutil -c icns .build/Glow.iconset -o .build/Glow.icns
fi
cp .build/Glow.icns "$app/Contents/Resources/Glow.icns"
plutil -lint Info.plist
cp Info.plist "$app/Contents/Info.plist"
xcrun swiftc "${opts[@]}" -parse-as-library -O -whole-module-optimization Sources/*.swift -o "$app/Contents/MacOS/Glow"
codesign --force --sign - --timestamp=none --options runtime "$app"
codesign --verify --strict --verbose=2 "$app"
echo "Built $app"
