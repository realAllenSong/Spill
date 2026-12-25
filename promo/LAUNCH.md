# Spill launch plan

Status: prepared while private. Nothing below has been posted or submitted. The author decides each step.

## 0. Go / no-go (the author)

- [ ] Read README.md and README.zh.md on GitHub (private view).
- [ ] Licence stays GPL-3.0 (chosen because the item-moving approach follows Ice and Thaw, both GPL-3.0; the ThunderTalk default of AGPL + CLA + commercial licence would need that question settled first).
- [ ] Store notarization credentials once: `xcrun notarytool store-credentials Spill-notary --apple-id <Apple ID> --team-id VA85NH6QKH` (asks for an app-specific password).
- [ ] Make public: `gh repo edit realAllenSong/Spill --visibility public --accept-visibility-change-consequences`

## 1. Right after going public (Claude can do these once the author says go)

- [ ] `NOTARIZE=1 scripts/package.sh` → `dist/Spill-0.2.0.zip`, sha256 written into `packaging/homebrew/spill.rb`.
- [ ] CI runs on the next push (it is skipped while private); confirm green.
- [ ] `git tag v0.2.0 && git push origin v0.2.0`; `gh release create v0.2.0 dist/Spill-0.2.0.zip --notes-file <CHANGELOG 0.2.0 section>`.
- [ ] Homebrew: copy `packaging/homebrew/spill.rb` to `realAllenSong/homebrew-tap/Casks/`, add it to the tap README, `brew install --cask realallensong/tap/spill` in a clean shell.
- [ ] GitHub Pages from `docs/` on main; check https://spill.entropinia.com/.
- [ ] Social preview (Settings → General): `assets/social-preview.png`.
- [ ] Discussions on with a welcome post; seed issues from real gaps: macOS 26 support (help wanted), universal (Intel) build (help wanted), a localisation of the Settings window (good first issue).
- [ ] Baseline: stars, views, referrers, downloads, dated.

## 2. Lists and directories

| Where | Section | Rules / status |
| --- | --- | --- |
| serhii-londar/open-source-mac-os-apps | Menubar | one line, ≤ ~145 chars, alphabetical; slow to merge |
| jaywcjlove/awesome-mac | Menu Bar Tools | Chinese and English lines both; active |
| iCHAIT/awesome-macOS | Menu Bar | was bulk-closing PRs; check recent merges first |
| HelloGitHub | issue | Chinese audience, slow |

One-line description for lists: "Spill – Opens the menu bar items hidden behind a MacBook's notch from a small panel that grows out of the notch."

## 3. Posts (drafts; the author posts)

Order: X first (a short screen recording of clicking the notch and dragging an item in), Show HN the next morning (US time), then r/macapps, then the Chinese channels a day later.

### X (EN)

Spill: on a notched MacBook, menu bar items that don't fit sit under the camera and are never drawn.
Click the notch and they come out in a small panel. Click one, its menu opens. Command-drag an item onto the notch to tuck it away.
Free, open source, 29 MB.
github.com/realAllenSong/Spill

### Show HN

Title: Show HN: Spill – the menu bar items hidden behind the MacBook notch, one click away

First comment:
On a MacBook with a notch, menu bar items that don't fit are laid out under the camera housing and never drawn, and macOS gives no way to reach them. Spill sits right of the notch; clicking the notch grows a small panel out of it listing only the items that are tucked away. Clicking one moves it into view with a synthetic Command-drag (the technique Ice and Bartender use), clicks it, and moves it back when its menu closes. Command-dragging an item onto the notch tucks it.
It does one thing, uses about 29 MB and 0.17% CPU at idle (measured, script in the repo), makes no network connections, and is GPL-3.0. Tested on macOS 15.6 on one MacBook; macOS 26 is untested, and reports are welcome.

### Reddit r/macapps

Title: Spill: a free, open-source app that opens the menu bar items hidden behind the notch
Body: the Show HN comment, plus the hero picture.

### V2EX / 即刻 / 小红书 (ZH)

Spill：带刘海的 MacBook 上，菜单栏放不下的图标会被排到摄像头下面，根本看不到。
点一下刘海，一个小面板从刘海里长出来，被挡住的图标都在里面，点哪个开哪个。按住 Command 把图标拖到刘海上，就收起来了。
免费开源，不联网，内存 29 MB。
github.com/realAllenSong/Spill
<sub>macOS 15.6、16 英寸 MacBook Pro 上测试；macOS 26 尚未测试。</sub>

## 4. Follow-up (weekly for a month)

- `gh api repos/realAllenSong/Spill/traffic/views`, `/traffic/popular/referrers`, release downloads.
- Answer every issue and list maintainer; record what each channel brought in the project's memory.
