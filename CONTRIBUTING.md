# Contributing to Spill

Thanks for your interest in Spill. Bug reports, small fixes, features and docs are all welcome.

## Getting started

```bash
git clone https://github.com/realAllenSong/Spill.git
cd Spill
swift build              # debug build
swift test               # unit tests
scripts/build-app.sh     # release build, signed: build/Spill.app
```

You need macOS 15 and a Swift 6 toolchain (Xcode 16 or later). Spill needs Accessibility (and optionally Screen Recording) granted to the built app. Grant them yourself in System Settings; the script signs with your Apple Development certificate when it finds one, so the grants survive rebuilds.

## Where the code is

- `Sources/SpillCore`: the logic and the system access. Geometry, placement, finding status items, window capture, event taps, and the driver that moves an item into view and back.
- `Sources/Spill`: the app. The panel, Settings, the divider item, the hotkey and the command line.
- `Tests/SpillCoreTests`: unit tests for SpillCore.

Pure logic gets a unit test. If you add or change geometry, placement or any other calculation, put it in SpillCore and cover it in `Tests/SpillCoreTests`. Code that needs a real menu bar (event taps, window capture) is tried by hand; say what you tried in the pull request.

## Reporting a bug

Open an issue with the bug report template and include:

- your macOS version and display setup (built-in notched display, external display, or both)
- the output of `spill list --json`
- the output of `spill doctor --json`
- the lines in Console.app that start with `Spill:`

## Design

- The content is the product. A screen opens with one plain sentence of what is true.
- Typography and hairlines, not boxes. Warm paper, near-black ink, one terracotta accent (#C2562F); dark follows the system.
- Native controls and the system font. No stats or paths on main views.

## Pull requests

- Open an issue first for anything larger than a small fix.
- Keep pull requests focused, with a short note on what changes and why.
- Run `swift test` before you push.

## License and contributor agreement

Spill is licensed under the [GPL-3.0](LICENSE). Every contributor signs the [Contributor License Agreement](CLA.md) before their first pull request is merged. In short:

- the contribution is your own original work, and you have the right to submit it;
- you assign the copyright in your contribution to Zhiyuan Song (realAllenSong). Where an assignment is not possible, you grant Zhiyuan Song a perpetual, irrevocable, worldwide, royalty-free licence to use, modify, sublicense and relicense it.

Your contribution is released to everyone under the GPL-3.0. To sign, post the comment the CLA bot asks for on your pull request; it covers all your later contributions too.

## Questions

Open an issue on GitHub, or write to song@entropinia.com.

## Releasing

`scripts/package.sh` builds `dist/Spill-<version>.dmg` (the first download) and `.zip` (updates and Homebrew), signed with a Developer ID certificate, and writes the zip's sha256 into `packaging/homebrew/spill.rb`. `NOTARIZE=1 scripts/package.sh` also notarizes it with Apple and staples the ticket; for that, create a `notarytool` keychain profile once (`xcrun notarytool store-credentials Spill-notary`). Attach the zip to a GitHub release, then copy the cask to the tap repo. Bump the version in `Resources/Info.plist` first. macOS ties the Accessibility and Screen Recording grants to the signing certificate: on your own Mac, the Developer ID build needs them granted once more (the Apple Development build from `scripts/build-app.sh` keeps its own). A build started from a terminal borrows the terminal's grants, so test permissions with `open`, not by running the binary.
