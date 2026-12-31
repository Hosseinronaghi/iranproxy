#!/bin/bash
set -euo pipefail
src=build/macos/Build/Products/Release/iranproxy.app
for cpu in arm64 x86_64; do
  dir="build/package-$cpu"
  app="$dir/IranProxy.app"
  mkdir -p "$dir"
  ditto --arch "$cpu" "$src" "$app"
  for exe in iranproxy sing-box xray; do
    test "$(lipo -archs "$app/Contents/MacOS/$exe")" = "$cpu"
  done
  codesign --force --deep --sign - "$app"
  codesign --verify --deep --strict "$app"
  ln -s /Applications "$dir/Applications"
  file="IranProxy-macOS-$cpu.dmg"
  hdiutil create -srcfolder "$dir" -volname IranProxy -format UDZO -imagekey zlib-level=9 "$file"
  hdiutil verify "$file"
  shasum -a 256 "$file"
done
