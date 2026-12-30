<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">Glow · 光迹</h1>
<p align="center">A short trail of light for the Mac pointer.</p>
<p align="center"><a href="#build">Build</a> · <a href="README.md">简体中文</a></p>

<p align="center">
  <img src="docs/preview.png" width="544" alt="A blue trail follows a curved path and fades. One ring marks a left click and two mark a right click.">
</p>

Glow started with a small question. Where did Skydive just click?

The bit that took the most fiddling was the last few pixels of a drag. Scrub through a video, pause for half a second, then ease back a frame. The tip follows the change of direction while the old trail fades. Let go and there’s no extra click ring.

## Build

You’ll need macOS 14 or later and Xcode or Command Line Tools with Swift 6.

```sh
git clone https://github.com/itspeblo/glow.git
cd glow
./build.sh
open .build/光迹.app
```

Look for the little arrow with rays in the menu bar. There’s no main window. To keep Glow around, quit it from the menu and drag `.build/光迹.app` into Applications.

## Using Glow

A click gets one ring. A right click or Control-click gets two. Glow waits for mouse-up to decide, so dragging all the way back to where you started still counts as a drag.

Press **⌃⌥⌘ G** to pause or resume. The menu is in Chinese.

- **光色** changes the palette. The preview at the top of the menu updates as you pick a color.
- **仅显示点击** hides the trail. With Reduce Motion enabled, only brief, stationary rings appear.
- **仅跟随 Skydive** is off by default. Turn it on to show only mouse events that macOS attributes to Skydive or its helper. Keyboard actions and direct control activation won't show a trail.

Glow keeps recent pointer samples in memory and saves your preferences locally. It doesn't capture the screen, send data over the network, or move the pointer. Pausing removes the mouse event monitor.

## Tinkering

Start with `Trace.maxTrail` and `Trace.coastTime` in [Light.swift](Sources/Light.swift). [Overlay.swift](Sources/Overlay.swift) handles events and display timing. The color ramps live in [Optics.swift](Sources/Optics.swift).

```sh
./test.sh --logic   # Replay synthetic gestures and check the rendered pixels
./test.sh           # Briefly show the overlay and check its layers on a Mac desktop
```

[FluidCursor](https://github.com/lyfiiu/FluidCursor) was helpful for thinking about speed, [CursorTrail](https://github.com/mdrzn/cursor-trail) for the trade-off between time and distance, and [Comet Cursor](https://github.com/zaitsev-av/comet-cursor) for the taper.
