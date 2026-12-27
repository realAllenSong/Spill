<p align="center">
  <img src="assets/icon.png" width="80" alt="Spill logo" />
</p>

<h1 align="center">Spill</h1>

<p align="center">
  Every menu bar item on a notched MacBook, one click away.<br/>
  Items that do not fit are laid out under the camera and never drawn. Spill grows a small panel out of the notch with those items, and opens each one as if there were no notch.
</p>

<p align="center">
  <b>15 MB of memory and 0.33% CPU at idle, with 29 menu bar items</b> (<a href="evals/README.md">how it was measured</a>)
</p>

<p align="center">
  <a href="README.zh.md">中文文档</a> · <a href="https://spill.entropinia.com/">Website</a> · <a href="https://github.com/realAllenSong/Spill/releases/latest">Download</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0 License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-brightgreen" alt="Platform: macOS 15 or later" />
  <a href="https://github.com/realAllenSong/Spill/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/Spill?color=orange" alt="Latest release" /></a>
  <a href="https://github.com/realAllenSong/Spill/releases"><img src="https://img.shields.io/github/downloads/realAllenSong/Spill/total?color=blue" alt="Downloads" /></a>
  <img src="https://img.shields.io/badge/Swift-6-F05138" alt="Swift 6" />
</p>

<p align="center">
  <img src="assets/demo.gif" width="760" alt="Clicking the MacBook notch grows a black panel out of it listing five tucked-away items; clicking one opens its menu next to the notch; then an item is Command-dragged onto the notch, which opens, takes it and closes" />
  <br/><sub>The panel, the drop target and the tiles are Spill's own renders (<code>spill render</code>, generic sample items), animated by <code>scripts/make-demo.py</code>. The menu bar, the pointer, the timing and the item's menu (grey lines) are staged. <a href="assets/demo.mp4">MP4</a></sub>
</p>

---

Spill is a menu bar app for MacBooks with a notch. When the menu bar has more items than fit, macOS puts the extra ones under the camera housing and never draws them. Spill sits in the first slot right of the notch. Click it, or click the notch itself, and a black panel grows out of the notch with the items that are tucked away. Click one and its menu opens where it normally would. It is a small alternative to Bartender, Ice and Hidden Bar that does one thing.

Everything stays on your Mac: no telemetry, no account. Spill uses the network only to look for and download its own updates, sends nothing about you or your Mac, and you can turn that off.

Spill speaks English and Simplified Chinese and follows your system language. To pick one for Spill alone, use Settings, General.

## What's new in 0.4.1

Clicks and choices made while Spill is moving items are no longer lost. On macOS 27, the panel no longer opens by itself, and tucked items come out on an external display every time.

Every release: [Changelog](CHANGELOG.md) · [GitHub Releases](https://github.com/realAllenSong/Spill/releases).

## What it does

Each menu bar item is in one of three states. Set them on the **Items** page of Settings, or by dragging.

| State | What happens |
|-------|--------------|
| **Menu bar** | The item stays in the menu bar. |
| **Spill** | On the notched screen the item is tucked away, one click on the notch lists it. On an external display it stays in the menu bar. |
| **Hidden** | The item is tucked away and not listed in the panel either. |

The panel lists only the items that are tucked away. It never repeats the ones you can already see. The clock and Control Center are locked in the menu bar by macOS, so they always stay there.

<p align="center">
  <img src="assets/drag.png" width="600" alt="An item Command-dragged from the menu bar toward the notch, which has opened into a small black panel saying Drop it here" />
  <br/><sub>Command-drag an item onto the notch to tuck it away (drawn by <code>spill render --mouth --island</code>).</sub>
</p>

<p align="center">
  <img src="assets/settings.png" width="520" alt="Spill's Settings window, Items page: every menu bar item with a Menu bar, Spill or Hidden switch" />
  <br/><sub>Settings, Items page (sample items). "Menu bar" puts an item back where it was.</sub>
</p>

Spill is for the notch. When the Mac works on an external display, where there is room, Spill stands aside: items set to Spill come back into the menu bar, and they are tucked again when you are back on the built-in screen. Hidden items stay hidden everywhere. If that menu bar still overflows, the items it cannot draw are listed in a panel that drops from Spill's icon ([picture](assets/popover.png)).

Spill keeps itself right without being asked. When an app restarts and its item comes back, when a display is connected or the Mac wakes, it checks the menu bar and tucks or returns items as you set them. The check costs a few milliseconds and skips everything when nothing has moved.

## Install

With Homebrew:

```sh
brew install --cask realallensong/tap/spill
```

Or download `Spill-<version>.dmg` from [Releases](https://github.com/realAllenSong/Spill/releases/latest), open it and double-click the icon. Spill puts itself in Applications and opens. It is signed with a Developer ID and notarized by Apple.

After that Spill keeps itself up to date: it downloads a new version in the background and offers "Restart to Update", or puts it in when it quits. Turn this off in Settings, General.

Requirements: macOS 15 (Sequoia) or later, Apple silicon.

## First run

Spill has no Dock icon. It lives in the menu bar. The first time, a short guide lets you try it on a sample menu bar and takes you through these:

1. **Quit Bartender, Ice, Thaw or Hidden Bar** if one is running. They move the same items, and two apps moving the same items fight over positions.
2. **Allow Accessibility.** Required. Spill reads each item's name through it and uses it to move and open items.
3. **Allow Screen Recording** (optional). Spill uses it to take each item's picture. Without it the panel shows the app's icon instead.

You grant both in System Settings, Privacy & Security. When one is missing, the panel and Settings, General say so, with a button that opens the right pane.

## Use

- **Open the panel:** click the notch, click Spill's icon, or press Control-Option-Space.
- **Open an item:** click it. Spill moves it into the menu bar for as long as its menu or popover is open, then tucks it away again.
- **Right-click** an item to send it a right click, for apps that keep a second menu there.
- **Tuck an item:** Command-drag it from the menu bar onto the notch.
- **Put an item back:** drag its tile out of the panel up into the menu bar, or set it to Menu bar in Settings.
- **Close the panel:** press Esc, click the notch again, or click anywhere else.
- **Settings:** right-click Spill's icon. Items sets each item's state. General has click the notch to open, open at login and the permissions.

## Command line and agents

The app binary is also the command line tool:

```sh
ln -sf /Applications/Spill.app/Contents/MacOS/Spill ~/.local/bin/spill
```

```sh
spill list [--json]                  # every menu bar item: window id, app, name, frame, state, placement
spill show                           # open the panel
spill settings                       # open Settings
spill login on|off|status            # open Spill at login
spill click <id|name> [--right]      # open an item's menu as if you had clicked it
spill place <id|name> menubar|spill|hidden [--before <id|name>]   # choose where an item lives
spill doctor [--json]                # permissions and other bar managers
spill render out.png [--panel|--settings|--mouth] [--island] [--light|--dark] [--demo]
```

- An item's `state` is `visible`, `behindNotch` or `hidden`; its placement is `menuBar`, `spill` or `hidden`.
- `list`, `doctor` and `render` run in the calling process, so they report your terminal's permissions. `show`, `settings`, `click` and `place` are carried out by the running app with its own.
- `spill render` draws Spill's own interface to a PNG without putting anything on screen. Every picture on this page was made that way.
- Coding agents (Claude Code, Codex) can use it through [skill/SKILL.md](skill/SKILL.md).

## How it works

- **Finding items.** Every status item is a window at the status window level. Spill reads the window list and compares each frame with the notch rectangle from `NSScreen`. Names come from each app's Accessibility `AXExtrasMenuBar`.
- **Tucking.** Items set to Spill or Hidden sit left of an invisible divider, a status item 10 000 pt wide that pushes them off screen. Before and after closing the divider Spill checks that nothing you want visible went with it, and opens it again if something did. Quitting Spill removes the divider, and everything comes back.
- **Opening a tucked item.** Spill moves it into the visible stretch with a synthetic Command-drag, the mechanism Ice, Thaw and Bartender use, and clicks it, so its menu opens in its normal place. While a menu or popover is open the item stays; once it closes, the item goes back. The pointer is never hidden and ends where you left it.
- **Pictures.** `CGWindowListCreateImageFromArray` reads a window's own backing store, so it works for windows that are off screen. macOS shows its "Screen Recording is in use" indicator for a few seconds after every capture, so Spill never captures in the background. Each item is captured once; while the panel is open, the tucked items are captured again once a second, so a live label such as a temperature keeps moving. Pictures stay in memory, one per item, and are never written to disk.

## What you give up

- **An item has to be in the menu bar to open its menu.** macOS gives menus no other way to open, so a tucked item appears in the menu bar while its menu is open. Spill's own icon may slide under the notch during that time and comes back afterwards.
- **No room, no move.** If the menu bar is so full that nothing fits right of the notch, Spill presses the item where it is and its menu may open under the notch.
- **Accessibility is required.** Without it Spill can list items but not move or open them.
- **The recording indicator.** With Screen Recording allowed, macOS shows its purple indicator for about 10 seconds when Spill takes pictures: at launch, and while the panel is open.
- **Measured on one machine.** Built and tested on macOS 15.6 with a 16-inch MacBook Pro (M3 Max). On macOS 26 and 27 it is tested on virtual Macs with a stand-in notch, not yet on a MacBook with a real one. The release build is Apple silicon only.
- **The « on macOS 27.** While anything is tucked, macOS shows its own « at the left edge of the menu bar. Spill cannot remove it.
- **One manager at a time.** Do not run Spill together with Bartender, Ice, Thaw or Hidden Bar.

## Compared with other tools

Checked 2026-11-30 on each project's own page.

| | Spill | [Bartender](https://www.macbartender.com) | [Ice](https://github.com/jordanbaird/Ice) / [Thaw](https://github.com/thaw-app/Thaw) | [Hidden Bar](https://github.com/dwarvesf/hidden) |
|---|---|---|---|---|
| Price | Free | Paid (one-time or subscription) | Free | Free |
| Source | Open (GPL-3.0) | Closed | Open | Open (MIT) |
| Shows items hidden by the notch | Panel grown out of the notch | Yes, Bartender Bar | Yes, Ice Bar under the menu bar | No, it hides and shows a section |
| Drag onto the notch to tuck | Yes | No | No | No |
| Spacing, search, profiles, triggers | No | Yes | Some | No |

Pick Bartender or Ice if you want to arrange the whole menu bar in detail. Pick Spill if you want the notch to stop eating items and nothing else.

## FAQ

**Is it free?** Yes, and open source under the GPL-3.0.

**Does it send anything anywhere?** No. Its only network use is looking for and downloading its own updates, from GitHub, dl.entropinia.com or ModelScope. Those requests say nothing about you or your Mac, there is no telemetry, and Settings, General turns them off.

**Why does it need Accessibility?** To read each item's name and to move and click items. Spill does not read other windows or keystrokes; Screen Recording is used only for the pictures of the menu bar items themselves.

**How do I uninstall it?** Quit Spill (right-click its icon, Quit). Every item comes back to the menu bar at once. Then move Spill.app to the Trash; `brew uninstall --cask --zap spill` also removes its settings.

**Does it work without a notch?** Yes, on any display whose menu bar is full. There the panel drops from Spill's icon.

## Troubleshooting

- **An item stays out after its menu closed:** it goes back within a second of the menu closing; if it does not, run `spill doctor` and [open an issue](https://github.com/realAllenSong/Spill/issues) with the output of `spill list`.
- **Spill's icon is missing:** it may be under the notch while an item is shown; it comes back after. If not, quit and reopen Spill.
- **The permissions look granted but Spill says they are missing:** remove Spill from the list in Privacy & Security, add it again and reopen Spill.

## Build from source

You need macOS 15 and a Swift 6 toolchain (Xcode 16 or later).

```sh
git clone https://github.com/realAllenSong/Spill.git
cd Spill
swift test               # unit tests for SpillCore
scripts/build-app.sh     # release build, signed: build/Spill.app
```

The script signs with an Apple Development certificate when your keychain has one, so permissions survive rebuilds. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

Spill follows the item-moving approach of [Ice](https://github.com/jordanbaird/Ice) and its maintained fork [Thaw](https://github.com/thaw-app/Thaw): finding status item windows, capturing a window's own image, and bringing an item into view with a Command-drag and a click. See [NOTICE](NOTICE).

## License

GPL-3.0. You may use, change and share Spill; if you distribute a changed version, you share its source under the same licence. By sending a pull request you agree to the [Contributor License Agreement](CLA.md). Contact: song@entropinia.com.

© realAllenSong
