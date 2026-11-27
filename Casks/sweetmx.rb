# The SweetMX cask is kept in the sweetmx repository, in packaging/homebrew.
# `make cask` there fills in the release version and the disk image checksum
# and replaces the copy in the Homebrew tap at each release. Change the cask
# in the sweetmx repository, not in the tap. The cask token and the bundle ID
# come from the Makefile, so the cask and the app cannot name different ones.
cask "sweetmx" do
  version "1.1.2"
  sha256 "337af3895fff47eff0bcff7e19cce7737c09b10503183bb633013ca5ebb08e62"

  url "https://github.com/sagmans/sweetmx/releases/download/v#{version}/SweetMX-v#{version}-macOS.dmg"
  name "SweetMX"
  desc "Launcher for app search and clipboard history"
  homepage "https://github.com/sagmans/sweetmx"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :tahoe

  app "SweetMX.app"

  # The global hotkeys stay registered while the app runs, so it must stop
  # before its bundle is removed.
  uninstall quit: "com.sagmans.sweetmx"

  # Clips, recent apps, and preferences are user data: they go only when the
  # user asks with `--zap`, never on a plain uninstall or an upgrade.
  zap trash: [
    "~/Library/Application Support/SweetMX",
    "~/Library/Preferences/com.sagmans.sweetmx.plist",
  ]
end
