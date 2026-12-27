<p align="center">
  <img src="assets/icon.png" width="80" alt="Spill 图标" />
</p>

<h1 align="center">Spill</h1>

<p align="center">
  带刘海的 MacBook 上，每一个菜单栏图标都点得开。<br/>
  放不下的图标被排到摄像头下面，从来没画出来过。Spill 从刘海里长出一个小面板，把它们列出来，点一下就像没有刘海一样打开。
</p>

<p align="center">
  <b>29 个菜单栏图标时，内存 15 MB，闲置 CPU 0.33%</b>（<a href="evals/README.md">怎么测的</a>）
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="https://spill.entropinia.com/?lang=zh">官网</a> · <a href="https://github.com/realAllenSong/Spill/releases/latest">下载</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0 许可证" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-brightgreen" alt="平台：macOS 15 及以上" />
  <a href="https://github.com/realAllenSong/Spill/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/Spill?color=orange" alt="最新版本" /></a>
  <a href="https://github.com/realAllenSong/Spill/releases"><img src="https://img.shields.io/github/downloads/realAllenSong/Spill/total?color=blue" alt="下载量" /></a>
  <img src="https://img.shields.io/badge/Swift-6-F05138" alt="Swift 6" />
</p>

<p align="center">
  <img src="assets/demo.gif" width="760" alt="点一下 MacBook 刘海，一个黑色面板从里面长出来，列着五个被收起的图标；点其中一个，它的菜单在刘海旁打开；再按住 Command 把一个图标拖到刘海上，刘海张开收下它再合上" />
  <br/><sub>面板、拖放提示和图标是 Spill 自己渲染的界面（<code>spill render</code>，通用示例图标），由 <code>scripts/make-demo.py</code> 做成动画；菜单栏、指针、节奏和图标的菜单（灰色横线）是示意。<a href="assets/demo.mp4">MP4</a></sub>
</p>

---

Spill 是给带刘海的 MacBook 用的菜单栏应用。图标太多时，macOS 会把放不下的那部分排到摄像头下面，不再绘制。Spill 待在刘海右边第一格。点它，或者直接点刘海，一个黑色面板从刘海里长出来，里面是被收起的图标。点其中一个，它的菜单就在平时的位置打开。它是 Bartender、Ice、Hidden Bar 之外一个只做这一件事的小工具。

所有处理都在你的 Mac 上：不统计，不用账号。Spill 只在检查和下载自己的更新时联网，不发送任何关于你或这台 Mac 的信息，也可以关掉。

Spill 有英文和简体中文界面，跟随系统语言。想只让 Spill 用某种语言，到 Spill 的设置 → 通用里选。

## 0.4.1 新功能

Spill 正在移动图标时，你的点击和选择不会再丢。macOS 27 上，面板不会再自己弹出来，接外接屏时收起来的图标每次都会出来。

每个版本的详细内容：[更新日志](CHANGELOG.zh.md) · [GitHub Releases](https://github.com/realAllenSong/Spill/releases)。

## 它做什么

每个菜单栏图标有三种状态，在设置的 **Items** 页里选，或者直接拖。

| 状态 | 效果 |
|------|------|
| **Menu bar**（菜单栏） | 图标留在菜单栏里。 |
| **Spill** | 在刘海屏上收起，点一下刘海就能看到；接外接屏时留在菜单栏里。 |
| **Hidden**（隐藏） | 图标被收起，面板里也不列出。 |

面板里只列被收起的图标，看得见的不会重复出现。时钟和控制中心由 macOS 固定在菜单栏里，一直留在那儿。

<p align="center">
  <img src="assets/drag.png" width="600" alt="按住 Command 把一个图标从菜单栏拖向刘海，刘海张开成一个写着 Drop it here 的黑色小面板" />
  <br/><sub>按住 Command 把图标拖到刘海上就收起了（由 <code>spill render --mouth --island</code> 画出）。</sub>
</p>

<p align="center">
  <img src="assets/settings.png" width="520" alt="Spill 的设置窗口，Items 页：每个菜单栏图标都有 Menu bar、Spill、Hidden 三选一" />
  <br/><sub>设置，Items 页（示例图标）。选回 Menu bar，图标会回到原来的位置。</sub>
</p>

Spill 是为刘海准备的。接上外接屏、地方够用时，Spill 就退到一边：设成 Spill 的图标回到菜单栏，回到笔记本自己的屏幕时再自动收起。设成隐藏的图标在哪儿都保持隐藏。如果外接屏的菜单栏还是放不下，放不下的那些会列在 Spill 图标下面落下的面板里（[示意图](assets/popover.png)）。

Spill 会自己维持秩序。某个应用重启后图标冒回来、接上显示器、电脑从睡眠醒来时，它都会看一眼菜单栏，按你的设置把图标收起或放回。这次检查只要几毫秒，菜单栏没变就什么都不做。

## 安装

用 Homebrew：

```sh
brew install --cask realallensong/tap/spill
```

或者从 [Releases](https://github.com/realAllenSong/Spill/releases/latest) 下载 `Spill-<版本>.dmg`，打开后双击里面的图标，Spill 会把自己放进「应用程序」并打开。应用用 Developer ID 签名，并经过 Apple 公证。

之后 Spill 会自己更新：在后台下载好新版本，给一个「重启以更新」；不点的话，退出时装上。可以在设置 → 通用里关掉。

系统要求：macOS 15（Sequoia）及以上，Apple 芯片。

## 第一次使用

Spill 没有程序坞图标，只住在菜单栏里。第一次打开时，有个简短的引导让你在示例菜单栏上试一遍，并带你做完这几步：

1. **退出 Bartender、Ice、Thaw 或 Hidden Bar**（如果在运行）。它们移动的是同一批图标，两个应用同时移动会互相打架。
2. **允许「辅助功能」。** 必需。Spill 靠它读图标的名字，并移动、打开图标。
3. **允许「录屏」**（可选）。Spill 用它给每个图标拍一张图；不允许的话，面板里显示应用自己的图标。

两项都在「系统设置 › 隐私与安全性」里打开。缺哪一项，面板和「设置 › General」会直接说，并给一个跳到对应页面的按钮。

## 使用

- **打开面板：** 点刘海、点 Spill 的图标，或按 Control-Option-Space（⌃⌥空格）。
- **打开图标：** 点它。Spill 会在它的菜单或弹窗打开期间把它挪进菜单栏，关掉后再收回去。
- **右键**图标，等于在菜单栏里右键它，给那些在右键里放了第二个菜单的应用用。
- **收起图标：** 按住 Command 把它从菜单栏拖到刘海上。
- **放回图标：** 把面板里的图标往上拖回菜单栏，或在设置里改成 Menu bar。
- **关闭面板：** 按 Esc、再点一次刘海，或点别处。
- **设置：** 右键 Spill 的图标。Items 设置每个图标的状态；General 里有「点刘海打开」、开机启动和权限。

## 命令行与 agent

应用本身也是命令行工具：

```sh
ln -sf /Applications/Spill.app/Contents/MacOS/Spill ~/.local/bin/spill
```

```sh
spill list [--json]                  # 所有菜单栏图标：窗口 id、应用、名字、位置、状态、放置
spill show                           # 打开面板
spill settings                       # 打开设置
spill login on|off|status            # 开机启动
spill click <id|名字> [--right]      # 像在菜单栏里点它一样打开菜单
spill place <id|名字> menubar|spill|hidden [--before <id|名字>]   # 决定图标放哪儿
spill doctor [--json]                # 权限，以及是否有别的菜单栏管理工具在运行
spill render out.png [--panel|--settings|--mouth] [--island] [--light|--dark] [--demo]
```

- 图标的 `state` 是 `visible`、`behindNotch` 或 `hidden`；放置是 `menuBar`、`spill` 或 `hidden`。
- `list`、`doctor`、`render` 在调用它的进程里运行，所以报告的是你终端的权限；`show`、`settings`、`click`、`place` 交给正在运行的 Spill 用它自己的权限去做。
- `spill render` 把 Spill 的界面画成 PNG，不在屏幕上显示任何东西。本页所有图片都是这样画的。
- 编程 agent（Claude Code、Codex）可以通过 [skill/SKILL.md](skill/SKILL.md) 使用它。

## 工作原理

- **找图标。** 每个菜单栏图标都是一个处在状态栏层级的窗口。Spill 读系统窗口列表，把每个窗口的位置和 `NSScreen` 给出的刘海区域比较。名字来自各应用的辅助功能 `AXExtrasMenuBar`。
- **收起。** 设为 Spill 或 Hidden 的图标放在一条看不见的分隔条左边。分隔条是一个 10 000 pt 宽的状态栏项目，把它们挤出屏幕。合上分隔条前后，Spill 都会检查有没有想留着的图标被一起带走，有的话立刻重新打开。退出 Spill，分隔条消失，所有图标都回来。
- **打开收起的图标。** Spill 用一次模拟的 Command 拖动把它挪进看得见的那段菜单栏（Ice、Thaw、Bartender 用的也是这个办法），再点它，菜单就在正常位置打开。菜单或弹窗开着时图标留着，关掉后它回去。鼠标指针从不隐藏，最后停在你原来的位置。
- **图标的图片。** `CGWindowListCreateImageFromArray` 读的是窗口自己的绘制内容，所以屏幕外的窗口也能拍。每拍一次，macOS 都会把「正在录屏」的指示器亮几秒，所以 Spill 从不在后台拍。每个图标先拍一次；面板开着时，收起的图标每秒重拍一次，所以温度这类会变的数字会一直跟着动。图片只存在内存里，每个图标一张，从不写进硬盘。

## 你要接受的取舍

- **图标得在菜单栏里才能打开菜单。** macOS 只允许菜单从菜单栏上的图标打开，所以菜单开着的时候，被收起的图标会临时出现在菜单栏里，Spill 自己的图标这时可能被挤到刘海后面，关掉后都会复位。
- **没地方就挪不了。** 菜单栏满到刘海右边一格都没有时，Spill 只能原地按下这个图标，菜单可能会在刘海下面打开。
- **必须给辅助功能权限。** 没有它，Spill 只能列出图标，不能移动和打开。
- **录屏指示器。** 允许录屏后，Spill 拍图标图片时 macOS 会亮约 10 秒的紫色指示器：启动时一次，以及面板开着的时候。
- **只在一台机器上测过。** 构建和测试环境是 macOS 15.6 加一台 16 英寸 MacBook Pro（M3 Max）。macOS 26 和 27 是在虚拟 Mac 上用模拟的刘海测的，还没在带真刘海的 MacBook 上测过。发布版只支持 Apple 芯片。
- **macOS 27 上的 «。** 只要有图标收起来，系统就会在菜单栏左边显示自己的 «，Spill 去不掉它。
- **一次只用一个管理工具。** 不要和 Bartender、Ice、Thaw、Hidden Bar 同时运行。

## 和其他工具比

2026-11-30 根据各项目自己的页面整理。

| | Spill | [Bartender](https://www.macbartender.com) | [Ice](https://github.com/jordanbaird/Ice) / [Thaw](https://github.com/thaw-app/Thaw) | [Hidden Bar](https://github.com/dwarvesf/hidden) |
|---|---|---|---|---|
| 价格 | 免费 | 付费（买断或订阅） | 免费 | 免费 |
| 源码 | 开源（GPL-3.0） | 闭源 | 开源 | 开源（MIT） |
| 显示被刘海挡住的图标 | 从刘海长出的面板 | 有，Bartender Bar | 有，菜单栏下方的 Ice Bar | 没有，只能隐藏、显示一段 |
| 拖到刘海上收起 | 有 | 没有 | 没有 | 没有 |
| 间距、搜索、配置方案、触发条件 | 没有 | 有 | 部分 | 没有 |

想把整条菜单栏细细排布，选 Bartender 或 Ice；只想让刘海别再吞图标，选 Spill。

## 常见问题

**免费吗？** 免费，以 GPL-3.0 开源。

**会往外发数据吗？** 不会。Spill 只在检查和下载自己的更新时联网（GitHub、dl.entropinia.com 或 ModelScope），请求里没有任何关于你或这台 Mac 的信息，也没有统计。可以在设置 → 通用里关掉。

**为什么要辅助功能权限？** 读图标名字，以及移动、点击图标。Spill 不读其他窗口，也不读键盘输入；录屏权限只用来拍菜单栏图标本身。

**怎么卸载？** 先退出 Spill（右键图标，Quit），所有图标立刻回到菜单栏，再把 Spill.app 扔进废纸篓；用 `brew uninstall --cask --zap spill` 会连设置一起删掉。

**没有刘海能用吗？** 能，只要菜单栏满了就有用。那时面板从 Spill 的图标下面落下。

## 故障排查

- **菜单关了图标还在外面：** 正常情况下菜单关闭一秒内就会收回。如果没有，运行 `spill doctor`，再附上 `spill list` 的输出[提个 issue](https://github.com/realAllenSong/Spill/issues)。
- **Spill 的图标不见了：** 可能是某个图标正被临时展开，它被挤到了刘海后面，之后会回来。如果一直不回来，退出再打开 Spill。
- **权限明明给了，Spill 还说没有：** 在「隐私与安全性」的列表里删掉 Spill，再重新添加并重开 Spill。

## 从源码构建

需要 macOS 15 和 Swift 6 工具链（Xcode 16 及以上）。

```sh
git clone https://github.com/realAllenSong/Spill.git
cd Spill
swift test               # SpillCore 的单元测试
scripts/build-app.sh     # 发布版构建并签名：build/Spill.app
```

钥匙串里有 Apple Development 证书时，脚本会用它签名，这样重新构建后权限不会丢。详见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 致谢

Spill 移动图标的办法沿用了 [Ice](https://github.com/jordanbaird/Ice) 和它持续维护的分支 [Thaw](https://github.com/thaw-app/Thaw)：找到状态栏图标的窗口、读取窗口自己的图像、用一次 Command 拖动加一次点击把图标挪进视野。详见 [NOTICE](NOTICE)。

## 许可证

GPL-3.0。你可以使用、修改、分享 Spill；如果分发修改后的版本，需要以同样的许可证公开它的源码。提交 pull request 即表示你同意[贡献者许可协议](CLA.md)。联系：song@entropinia.com。

© realAllenSong
