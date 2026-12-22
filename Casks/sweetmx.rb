# The SweetMX cask is kept in the sweetmx repository, in packaging/homebrew.
# `make cask` there fills in the release version and the disk image checksum
# and replaces the copy in the Homebrew tap at each release. Change the cask
# in the sweetmx repository, not in the tap. The cask token and the bundle ID
# are filled in from the Makefile values.
cask "sweetmx" do
  version "1.4.1"
  sha256 "badfb8fe34cd76f088777adff9ad2dcc22871b5b389236edb99e196de5730820"

  url "https://github.com/sagmans/sweetmx/releases/download/v#{version}/SweetMX-v#{version}-macOS.dmg"
  name "SweetMX"
  desc "Launcher for app search, clipboard history, scratchpad, and tiling"
  homepage "https://github.com/sagmans/sweetmx"

  livecheck do
    url :url
    strategy :github_latest
  end

  # Matches LSMinimumSystemVersion (macOS 26 Tahoe) in Resources/Info.plist.
  depends_on macos: :tahoe

  app "SweetMX.app"

  # The global hotkeys stay registered while the app runs, so it must stop
  # before its bundle is removed.
  uninstall quit: "com.sagmans.sweetmx"

  # Clips, recent apps, scratchpad notes, saved settings, and window manager
  # config/session files are user data: they go only when the user asks with
  # `--zap`, never on a plain uninstall or an upgrade.
  zap trash: [
    "~/Library/Application Support/SweetMX",
    "~/Library/Preferences/com.sagmans.sweetmx.plist",
  ]
end
