<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">Glow · 光迹</h1>
<p align="center">macOS 鼠标拖尾与点击提示</p>
<p align="center">
  <a href="https://github.com/itspeblo/glow/releases/latest/download/Glow-macOS.zip"><b>下载 macOS 版</b></a> · <a href="#使用">使用</a> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/preview.png" width="544" alt="光迹的鼠标拖尾、左键单圈和右键双圈">
</p>

## 安装

[**下载 Glow-macOS.zip**](https://github.com/itspeblo/glow/releases/latest/download/Glow-macOS.zip) · macOS 14+ · Apple 芯片和 Intel 通用

解压后将 `光迹.app` 拖到「应用程序」，双击打开。设置在菜单栏的小箭头里。

这个版本没有 Developer ID 签名，也未经过 Apple 公证。首次打开若提示无法验证开发者，请先确认下载来源和文件完整性，再按 [Apple 的说明](https://support.apple.com/zh-cn/102445)前往「系统设置 → 隐私与安全性」选择「仍要打开」。

<details>
<summary>从源码编译</summary>

需要支持 Swift 6 的 Xcode 或 Command Line Tools。

```sh
git clone https://github.com/itspeblo/glow.git
cd glow
./build.sh
open .build/光迹.app
```

</details>

## 使用

光迹常驻菜单栏。按 <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>G</kbd> 暂停或继续。

左键单圈，右键或 Control 点按双圈。松开鼠标时才显示，拖拽不触发。

- **光色**　极光、晚霞、青柠。
- **仅显示点击**　关闭拖尾，保留点击提示。
- **仅跟随 Skydive**　只显示 Skydive 的鼠标操作。默认关闭。

开启 macOS 的「减弱动态效果」后，光迹只显示静态点击提示。

## 实现

用 Swift 和 AppKit 编写，无第三方依赖。[Overlay.swift](Sources/Overlay.swift) 处理鼠标事件和屏幕刷新，[Light.swift](Sources/Light.swift) 计算轨迹，[Optics.swift](Sources/Optics.swift) 负责配色和光效。

光迹不联网、不录屏。鼠标坐标只在内存里短暂保留，暂停时会移除鼠标监听。

[测试与性能数据](Tests/RESULTS.md) · [生成预览图](Tools/demo.sh)

## 参考

[FluidCursor](https://github.com/lyfiiu/FluidCursor) · [CursorTrail](https://github.com/mdrzn/cursor-trail) · [Comet Cursor](https://github.com/zaitsev-av/comet-cursor)
