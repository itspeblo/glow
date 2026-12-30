#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
opts=(-swift-version 6 -target "$(uname -m)-apple-macosx14.0" -module-cache-path .build/ModuleCache
      -parse-as-library -O -whole-module-optimization)
run() {
    local name="$1"
    shift
    local -a files
    files=(Sources/Light.swift Sources/Optics.swift)
    case "$name" in
      Checks|Boundary|Tracking|Display) files+=(Sources/Overlay.swift) ;;
    esac
    echo "→ $name"
    xcrun swiftc "${opts[@]}" "${files[@]}" "Tests/$name.swift" -o ".build/$name"
    ".build/$name" "$@"
}
case "${1:-}" in
    --logic)
        run Checks --logic
        for probe in Tracking Boundary MotionCheck Drag Precision Reignite Response Coverage; do
            run "$probe"
        done ;;
    --display) run Display --long --drag ;;
    --perf) run Perf ;;
    ""|--export) run Checks "$@" ;;
    *) echo 'Usage: ./test.sh [--logic | --display | --perf | --export]' >&2; exit 64 ;;
esac
