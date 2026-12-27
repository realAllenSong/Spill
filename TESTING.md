# Testing Spill on a real Mac

`swift test` covers the decisions: `Tests/SpillCoreTests/ReconcileTests.swift` walks through every situation the menu bar can be in (back on the notch with no divider, a divider that left items under the notch, an app that restarted, an external display, the icon pushed out of view…) and checks what Spill decides to do. Add a test there for every bug that is fixed.

What the tests cannot cover is macOS itself. Before a release, on a notched MacBook with a few items set to Spill and one set to Hidden, go through the list below. After each step the menu bar must look the same: items set to Spill and Hidden out of sight, Spill's icon right of the notch, and the panel listing what is tucked. Clicking a tile must open that item's menu.

Two scripts use the built app over and over and are part of the release gate. `python3 scripts/soak.py` takes about a minute and can run on a Mac in use: it opens and closes the panel, Settings, the guide and What's New where nobody sees them, reads the menu bar, starts and quits copies, and fails on a hang, a crash, a window that is never released, or memory, threads or files that keep growing. `scripts/mac-check/again.py` tucks, clicks, restarts apps, changes the display and puts it to sleep in random order; it only runs on throwaway Macs (`gh workflow run mac-check.yml`, macOS 15, 26 and 27). Those have no real notch and no second display, only stand-ins, so the list below stays.

Watch what Spill does while you go:

To check only that a build starts, without it touching your menu bar, run it with `SPILL_QUIET=1`.

```sh
log stream --predicate 'process == "Spill" AND eventMessage CONTAINS "Spill:"' --style compact
```

| # | Do this | Expect |
|---|---------|--------|
| 1 | Quit Spill and open it again | Items tucked within 2 s; nothing moves after that |
| 2 | Restart the Mac (Spill opens at login) | Same as 1 |
| 3 | Sleep (close the lid), wake, unlock | Same layout, no items left out |
| 4 | Lock the screen, unlock | Same layout |
| 5 | Connect an external display (lid open or closed) | Every tucked item is back in the menu bar there, in the order it had on that display; Hidden stay hidden |
| 6 | Disconnect it | Items set to Spill tucked again within a few seconds |
| 7 | Quit and reopen an app whose item is set to Spill | Its item is tucked again |
| 8 | Quit and reopen an app whose item is set to Menu bar | Its item stays in the menu bar |
| 9 | Switch to a full-screen app and back | Same layout |
| 10 | Click the notch, click a tile | Its menu opens; it goes back when the menu closes |
| 11 | Click the notch while the purple recording indicator is on | Panel opens |
| 12 | Open the panel and watch an item with a live label (a temperature) | The value moves while the panel is open |
| 13 | Command-drag an item onto the notch | It is tucked and listed in the panel |
| 14 | Drag a tile out of the panel into the menu bar | It stays there; the other tucked items stay tucked |
| 15 | Open the disk image and double-click Spill | A small window, then Spill opens from Applications and the image is ejected |
| 16 | First launch on a Mac that never had Spill | The guide opens; every step works with the mouse, with Return, and by skipping |
| 17 | With an update ready, click Restart to Update | Spill comes back as the new version, items tucked, What's New shown once |

The guide's clicks can be tried without touching the pointer: `spill render out.png --welcome --step 1 --clicks "525,22>380,40 360,22"` prints the step it ends on. An update can be tried from files on this Mac with `SPILL_QUIET=1 SPILL_UPDATE_FEED=<file.json>` (`{"version", "zip", "sha256"}`), and the installer with `SPILL_INSTALL_INTO=<folder>`.

If a step fails, note the time and the step; the log above shows what Spill saw and did (clicks on the notch, the icon and outside the panel are logged with positions).
