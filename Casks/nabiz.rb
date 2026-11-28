# Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
# Install: brew install --cask matakartal/nabiz/nabiz   (after: brew tap matakartal/nabiz https://github.com/matakartal/nabiz && brew trust matakartal/nabiz)
cask "nabiz" do
  version "1.12.0"
  sha256 "b5b9e7e83665a2140e3f19e23cd0f377c2bbe22880be15cb865a2e77df55880a"

  url "https://github.com/matakartal/nabiz/releases/download/v#{version}/Nabiz-#{version}.dmg"
  name "Nabız"
  desc "Menu bar system monitor with one-tap fixes, AI chat and developer tools"
  homepage "https://github.com/matakartal/nabiz"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: :sonoma

  app "Nabiz.app"

  zap trash: [
    "~/Library/Application Support/Nabiz",
    "~/Library/Caches/app.nabiz.menubar",
    "~/Library/Preferences/app.nabiz.menubar.plist",
  ]
end
