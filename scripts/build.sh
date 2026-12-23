#!/bin/bash
# Builds build/Brinkpad.app.
#
#   scripts/build.sh              for this Mac, signed for local use
#   scripts/build.sh --release    universal, plus a DMG and its checksum
#   scripts/build.sh --install    also copies it to /Applications and opens it
#
# VERSION sets the version number. SIGN_IDENTITY overrides the signing identity.
set -euo pipefail
cd "$(dirname "$0")/.."

release=false install=false
for arg in "$@"; do
  case "$arg" in
    --release) release=true ;;
    --install) install=true ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

version="${VERSION:-0.3.1}"
app=build/Brinkpad.app
flags=(-c release --product Brinkpad)
# SwiftPM records the oldest supported macOS as the SDK, which makes newer systems
# draw the app in its old look. Tell the linker which SDK it really is.
sdk="$(xcrun --sdk macosx --show-sdk-version)"
for word in -platform_version macos 14.0 "$sdk"; do flags+=(-Xlinker "$word"); done

if $release; then
  # Separate builds joined with lipo, so this needs no Xcode project.
  binaries=()
  for arch in arm64 x86_64; do
    swift build "${flags[@]}" --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch"
    binaries+=("$(swift build "${flags[@]}" --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch" --show-bin-path)/Brinkpad")
  done
else
  swift build "${flags[@]}"
  binaries=("$(swift build "${flags[@]}" --show-bin-path)/Brinkpad")
fi

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/Brinkpad"
strip -x "$app/Contents/MacOS/Brinkpad"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp -R Resources/*.lproj Resources/AppIcon.icns "$app/Contents/Resources/"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$app/Contents/Info.plist"

# Releases are ad hoc signed unless told otherwise: a personal development
# certificate would put its owner's email address in every download. Local builds
# prefer a real certificate, so macOS remembers permissions between builds.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]] && ! $release; then
  identity="$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ {print $2; exit}')"
fi
options=(--force --options runtime)
[[ "$identity" == "Developer ID"* ]] && options+=(--timestamp)
codesign "${options[@]}" --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app ($version)"

if $release; then
  # The disk image holds the app next to a link to Applications, ready to drag.
  # Its name has no version, so the download link in the README never changes.
  stage="$(mktemp -d)"
  trap 'rm -rf "$stage"' EXIT
  ditto "$app" "$stage/Brinkpad.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -ov -fs HFS+ -format UDZO -volname "Brinkpad $version" -srcfolder "$stage" build/Brinkpad.dmg
  (cd build && shasum -a 256 Brinkpad.dmg | tee Brinkpad.dmg.sha256)
fi

if $install; then
  pkill -x Brinkpad || true
  # Opening it again fails while the old one is still closing.
  while pgrep -xq Brinkpad; do sleep 0.2; done
  rm -rf /Applications/Brinkpad.app
  ditto "$app" /Applications/Brinkpad.app
  open /Applications/Brinkpad.app
fi
