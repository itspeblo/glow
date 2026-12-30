#!/bin/bash
# Regenerate the README artwork. Only this script needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/frames docs
if [[ ! -f .build/Glow.iconset/icon_128x128@2x.png || Tools/Icon.swift -nt .build/Glow.iconset/icon_128x128@2x.png ]]; then
    xcrun swiftc Tools/Icon.swift -module-cache-path .build/ModuleCache -o .build/makeIcon
    .build/makeIcon .build/Glow.iconset
fi
cp .build/Glow.iconset/icon_128x128@2x.png docs/icon.png
xcrun swiftc -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -module-cache-path .build/ModuleCache \
    -parse-as-library -O Sources/{Light,Optics,Overlay,Preview}.swift Tools/RenderPreview.swift -o .build/preview
.build/preview .build/frames
ffmpeg -y -loglevel error -framerate 60 -i .build/frames/%03d.png \
    -vf "scale=544:244:flags=lanczos" -f apng -plays 0 -compression_level 8 docs/preview.png
