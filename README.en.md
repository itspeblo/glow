<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">Glow · 光迹</h1>
<p align="center">Cursor trails and click indicators for macOS</p>
<p align="center">
  <a href="https://github.com/itspeblo/glow/releases/latest/download/Glow-macOS.zip"><b>Download for macOS</b></a> · <a href="#usage">Usage</a> · <a href="README.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/preview.png" width="544" alt="Cursor trail, single ring for a left click and double ring for a right click">
</p>

## Install

[**Download Glow-macOS.zip**](https://github.com/itspeblo/glow/releases/latest/download/Glow-macOS.zip) · macOS 14+ · Apple silicon and Intel

Unzip the archive, move `光迹.app` to Applications, and open it. Look for the arrow icon in the menu bar.

This build has an ad hoc signature and hasn't been notarized by Apple. If macOS can't verify the developer, check the source and integrity of the download before using **Open Anyway** in System Settings → Privacy & Security. See [Apple's guide](https://support.apple.com/en-us/102445).

<details>
<summary>Build from source</summary>

Requires Xcode or Command Line Tools with Swift 6.

```sh
git clone https://github.com/itspeblo/glow.git
cd glow
./build.sh
open .build/光迹.app
```

</details>

## Usage

Glow runs in the menu bar. Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>G</kbd> to pause or resume.

A left click shows one ring. A right click or Control-click shows two. Rings appear on release and never after a drag.

The menu is in Chinese.

- **光色** — Choose a palette (Aurora, Sunset, or Lime).
- **仅显示点击** — Hide the trail and keep click indicators.
- **仅跟随 Skydive** — Show only mouse events attributed to Skydive. Off by default.

With Reduce Motion enabled, Glow shows only stationary click indicators.

## Implementation

Glow uses Swift and AppKit with no third-party dependencies. [Overlay.swift](Sources/Overlay.swift) handles input and display timing, [Light.swift](Sources/Light.swift) computes the path, and [Optics.swift](Sources/Optics.swift) defines the colors and textures.

Glow keeps recent pointer samples in memory. It doesn't capture the screen or connect to the network. Pausing removes the mouse event monitor.

[Tests and measurements (Chinese)](Tests/RESULTS.md) · [Preview script](Tools/demo.sh)

## References

[FluidCursor](https://github.com/lyfiiu/FluidCursor) · [CursorTrail](https://github.com/mdrzn/cursor-trail) · [Comet Cursor](https://github.com/zaitsev-av/comet-cursor)
