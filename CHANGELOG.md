# Changelog

## 0.4.1 (unreleased)

- **A Hidden item set to Spill on an external display shows up there.** Items set to Spill stay in the menu bar while the Mac works on a display without a notch, but one that had been Hidden stayed out of sight until the display was unplugged.
- **On macOS 27 the panel no longer opens by itself when Spill moves its icon.** Spill took its own move for a click on the notch, and the open panel then blocked the moves that followed.
- **The menu bar is put right sooner after a display is connected.** If the panel had just been open, Spill waited for its next regular look, a few seconds longer than needed.
- **Clicks and choices made while Spill is moving items are no longer lost.** Opening an item or choosing its place during those seconds did nothing; now it happens as soon as the move is done.
- **On macOS 27, tucked items come out on an external display every time.** Some stayed out of sight, because macOS 27 reports their place differently.

## 0.4.0 (2026-12-27)

- **Spill works on macOS 26 and macOS 27.** 0.3.0 quit within two seconds of opening on both. Tucking, hiding, opening a tucked item's menu, putting items back, a restarted app and a crowded menu bar are now checked on macOS 15, 26 and 27.
- **On macOS 26 Spill finds its own icon again.** Menu bar items there belong to Control Center, and the window number macOS gives an app for its own item is a stand-in that Spill could not use. Spill now finds the real window by its place, and waits for it when it has just been made.
- **On macOS 27 a tucked item opens right where it is.** The whole menu bar is one window there, so Spill reads the items through Accessibility. Tucked items sit behind the « that macOS shows at the left edge. Clicking one in the panel opens its menu there, without the item moving first. When Spill does have to move an item, it drags it with the pointer for a moment and puts the pointer back.

## 0.3.0 (2026-12-25)

- **Spill updates itself.** It looks for a new version shortly after launch and every six hours, downloads it in the background and offers a small "Restart to Update"; otherwise the new version goes in when Spill quits. Each one is checked first (its checksum, Apple's seal, the same developer's signature), and if it does not start, the previous version comes back by itself. This is the only thing Spill uses the network for, and nothing about you or your Mac is sent. Settings, General turns it off.
- **Double-click to install.** The download is now a disk image. Double-click the icon and Spill puts itself in Applications and opens; nothing to drag. Opened from Downloads, it does the same.
- **A short guide on first launch.** Tuck an icon, open the notch and click an item on a sample menu bar, then set the permissions and a few choices. Every step can be skipped, and Settings, About opens it again.
- **Choose the language in Settings.** Same as the Mac, English or 简体中文. It changes at once.

## 0.2.7 (2026-12-25)

- **An external display gets the whole menu bar back.** Plugging one in while Spill runs now brings back every tucked item except the ones set to Hidden. Before, only items set to Spill came back; items never set to anything, and items set to Menu bar that the notch had pushed out, stayed out of sight.
- **And in the order you left it.** Items used to be dragged back one at a time and could end up in a different order. Now the divider simply opens, and the few items Spill had moved go back to where they were on that display.

## 0.2.6 (2026-12-06)

- **Siri no longer opens by itself.** If an item owned by macOS's SystemUIServer (the one Siri's item belongs to) was set to Spill, every attempt to tuck it failed and was taken as a click on Siri. Spill now leaves SystemUIServer's items where they are.
- **The pointer no longer jumps.** Moving an item puts the pointer back where it was when the move began, which was a jump if your hand was moving. Spill now waits for the pointer to rest before it moves anything.

## 0.2.5 (2026-12-05)

- **The panel always shows up.** After hours of use, clicking the notch could open nothing: macOS had stopped drawing the one window the panel kept reusing, and every click closed it again. The panel now opens in a new window each time, and if that window has not reached the screen a moment later, Spill opens it again in another.

## 0.2.4 (2026-12-05)

- **One decision for every situation.** Launch, wake, a display coming or going, an app restarting and the slow timer all ask the same question, "what does the menu bar need now", answered by one function with no access to the system. The same menu bar and the same choices always give the same result, whatever happened first. 14 scenario tests cover it. A release checklist for a real Mac is in [TESTING.md](TESTING.md).

## 0.2.3 (2026-12-02)

- **Fewer pictures, a quieter menu bar.** Spill no longer captures in the background. While the panel is open its items are retaken once a second, so a temperature keeps moving there. Before, a temperature item made Spill capture every minute or two, which lit the recording indicator each time and could push Spill's icon under the notch.

## 0.2.2 (2026-12-02)

- **Simplified Chinese.** The panel, Settings, the drop target and the menu follow the system language, or the language chosen for Spill in System Settings, Language & Region. `SPILL_LANG=en` or `zh` overrides it, for example for `spill render`.
- **Long one-word names stay on one line** in the panel (GlobalProtect no longer breaks mid-word).

## 0.2.1 (2026-12-01)

- **Back on the notch after starting on an external display.** Spill now closes its divider over items meant to be tucked even when they only happen to be out of sight under the notch or the app menus, and it places the divider right of every one of them. Before, a Spill started on an external display tucked nothing when the Mac went back to the built-in screen.

## 0.2.0 (2026-11-30)

The first public release.

- **The notch opens.** On a notched MacBook the panel grows out of the notch; clicking the notch opens and closes it. On a display without a notch it drops from Spill's icon.
- **Three states per item.** Menu bar, Spill (tucked, one click away) or Hidden (tucked and not listed), on the Items page of Settings or with `spill place`. The panel lists only what is tucked away, never what is already visible.
- **Drag in, drag out.** Command-drag a menu bar item onto the notch (or onto Spill's icon) and it opens like a mouth to take it. Drag a tile out of the panel up into the menu bar to put it back next to the item it sat beside.
- **Opening a tucked item.** It is moved into view, clicked, and kept there for as long as its menu or popover is open (popovers at the status window level count too); once it closes the item goes back within about a second. The pointer is never hidden.
- **Putting one item back leaves the others tucked.** When a move or the divider placement fails, the divider is closed again (unless that would hide an item you keep in the menu bar) and the item keeps its old state; an icon shoved out of view is put back instead of keeping the divider open.
- **Stands aside on an external display.** Items set to Spill stay in the menu bar while the Mac works on a display without a notch and are tucked again on the built-in screen; Hidden items stay hidden everywhere. Nothing is moved and nothing can be dropped there.
- **Spill's icon stays in the first slot right of the notch.** macOS never draws an item in the first ~35 pt right of the notch; Spill no longer places anything there.
- **Self-healing.** After an app restart, a display change or wake, Spill tucks or returns items as you set them. The check runs every 8 s and costs a few milliseconds when nothing moved (it used to read every app's labels on the main thread, about 0.5 s).
- **Fewer recording indicators.** Item pictures are captured once per item and again only when the width changes or after 30 minutes; every capture made macOS show its Screen Recording indicator, whose 48 pt slot pushed the items next to the notch about.
- **Footprint:** 29 MB of memory, 0.17% CPU at idle with 27 menu bar items on a 16-inch MacBook Pro (M3 Max), measured with `evals/footprint.sh`.
- **Command line:** `list`, `show`, `settings`, `login on|off|status`, `click`, `place`, `doctor`, `render`; an agent skill in `skill/`.
- **New mark:** a black pill (the notch, grown) with menu bar items tumbling out of it.
- **Signed with a Developer ID and notarized.**

## 0.1.0

First working version, not released: lists every menu bar item, including those behind the notch, and opens them as if clicked.
