<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">Glow · 光迹</h1>
<p align="center">给 Mac 的鼠标指针留一小段光。</p>
<p align="center">
  <a href="#安装">安装</a> · <a href="Tests/RESULTS.md">怎么测手感</a> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/preview.png" width="544" alt="青蓝色的光带跟着指针转弯，停下后收短。左键点出一圈，右键点出两圈。">
</p>

最早做光迹，只是想看清 Skydive 刚才点了哪儿。没想到，最费功夫的是拖进度条时的最后几像素。

试试往前拖一大截，停半秒，再往回挪一点。光带跟着折回来，旧的那截慢慢收掉。松手也不会多冒个圈。

## 安装

需要 macOS 14 或更新版本，以及带 Swift 6 的 Xcode 或命令行工具。

```sh
git clone https://github.com/itspeblo/glow.git
cd glow
./build.sh
open .build/光迹.app
```

光迹没有主窗口。启动后，在菜单栏找一个带光线的小箭头。

想留着用，可以从菜单里退出光迹，再把 `.build/光迹.app` 拖进「应用程序」。

## 用起来

**左键一圈，右键两圈。** 按下时还不知道你要点还是要拖，所以光迹等到松手才画圈。拖出去再回到原点也算拖动。按住 Control 点按和右键一样。

**⌃⌥⌘ G** 随时暂停或继续。也可以点菜单栏的小箭头，试试这几个选项。

- **光色**　极光、晚霞、青柠。菜单顶上能直接看效果。
- **仅显示点击**　录教程时如果只想标出点了哪里，打开这项就好。系统开启「减弱动态效果」时会自动隐藏拖尾，只留下短暂的静态光圈。
- **仅跟随 Skydive**　默认关闭。勾上后，自己接过鼠标，光效就会消失。这个开关只认 macOS 标明来源的鼠标事件，键盘操作和直接调用控件不会亮。

<details>
<summary>想改改拖尾的手感？</summary>

[Light.swift](Sources/Light.swift) 里的 `Trace` 决定光带长什么样。尖端用最新坐标，平滑处理只碰后面的点。快划时最长 212 pt，停下后用不到半秒收完。想调长度，从 `maxTrail` 开始。想调停下来的节奏，看看 `coastTime`。

[Overlay.swift](Sources/Overlay.swift) 负责鼠标事件、屏幕刷新和透明窗口。[Optics.swift](Sources/Optics.swift) 里是三套颜色和光带的明暗分布。

```sh
./test.sh --logic   # 离线回放，包含慢拖、折返、跨屏和点击判定
./test.sh           # 在桌面上短暂显示光效，检查窗口和图层
```

调参数时，可以用[这几条轨迹](Tests/RESULTS.md)复测。菜单里的动画和上面的动图都走同一套绘制代码。

</details>

<details>
<summary>光迹能看到什么？</summary>

运行时，光迹读取鼠标的位置、按键和事件来源，在内存里短暂保留绘制所需的坐标。只有偏好设置会写入磁盘。它不录屏、不联网，也不会移动系统指针。暂停会移除鼠标监听，退出后不会自动启动。

</details>

## 参考

调速度曲线时看了 [FluidCursor](https://github.com/lyfiiu/FluidCursor)，处理拖尾的长度和寿命时参考了 [CursorTrail](https://github.com/mdrzn/cursor-trail)。[Comet Cursor](https://github.com/zaitsev-av/comet-cursor) 的渐细笔触也很值得一看。
