# Template for the Homebrew cask of Spill. It does not install from this repo: copy it to
# Casks/spill.rb in the tap repo realAllenSong/homebrew-tap, next to thundertalk.rb and asmo.rb.
# Fill in sha256 once the release zip exists: shasum -a 256 Spill-<version>.zip
# When the version changes, update `version` and `sha256` together.
cask "spill" do
  version "0.4.0"
  sha256 "e68709e95fecd7a2170ce4ffa68b27f64d9512743388e8ea2d087e1bb9608df1"

  url "https://github.com/realAllenSong/Spill/releases/download/v#{version}/Spill-#{version}.zip"
  name "Spill"
  desc "Menu bar items behind the notch, one click away"
  homepage "https://spill.entropinia.com/"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  # The zip is built with scripts/build-app.sh, which builds for the Mac it runs on.
  # Remove this line if the release zip becomes universal.
  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Spill.app"

  zap trash: [
    "~/Library/Application Support/Spill",
    "~/Library/Preferences/com.entropinia.spill.plist",
  ]

  caveats <<~EOS
    On first launch, allow Accessibility in System Settings, Privacy & Security.
    Screen Recording is optional and shows each item's real picture in the panel.
    Quit Bartender, Ice, Thaw or Hidden Bar first: they move the same menu bar items.
  EOS
end
