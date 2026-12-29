#!/bin/zsh
# Builds Glimt and installs it in ~/Applications.
#   --no-install  only builds build/Glimt.app
#   --dmg         only builds build/Glimt.dmg, to share: it runs on both Apple silicon and Intel
set -euo pipefail
cd "${0:A:h}"
app=build/Glimt.app
build=(swift build -c release --product Glimt)
[[ "${1:-}" == --dmg ]] && build+=(--arch arm64 --arch x86_64)
rm -rf build
mkdir -p $app/Contents/{MacOS,Resources}

# The code and the icon don't depend on each other.
$build &
code=$!
xcrun actool Resources/Glimt.icon Resources/Assets.xcassets --compile $app/Contents/Resources --app-icon Glimt \
  --accent-color AccentColor --platform macosx --minimum-deployment-target 14.0 \
  --output-partial-info-plist build/icon.plist --errors --warnings > build/icon.log || { cat build/icon.log; kill $code; exit 1; }
wait $code

cp "$($build --show-bin-path)/Glimt" $app/Contents/MacOS/
cp Resources/Info.plist $app/Contents/
# What installs updates. It has its own signature, so it is copied as it is.
mkdir $app/Contents/Frameworks
cp -R .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework $app/Contents/Frameworks/
cp .build/artifacts/sparkle/Sparkle/LICENSE $app/Contents/Resources/Sparkle-LICENSE.txt
codesign --force --sign - $app
codesign --verify --deep --strict $app
[[ "${1:-}" == --no-install ]] && exit

if [[ "${1:-}" == --dmg ]]; then
  lipo $app/Contents/MacOS/Glimt -verify_arch arm64 x86_64 || { echo "Glimt was not built for both kinds of Mac"; exit 1; }
  mkdir build/dmg
  cp -R $app build/dmg/
  ln -s /Applications build/dmg/Applications
  hdiutil create -quiet -volname Glimt -srcfolder build/dmg -format UDZO build/Glimt.dmg
  echo "Built build/Glimt.dmg"
  exit
fi

pkill -x Glimt && sleep 0.5 || true
mkdir -p ~/Applications
rm -rf ~/Applications/Glimt.app
cp -R $app ~/Applications/
echo "Installed ~/Applications/Glimt.app"
