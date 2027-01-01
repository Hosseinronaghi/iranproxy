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
  ln -s /Applications "$dir/Applications"
  for edition in full lite; do
    file="IranProxy-macOS-$cpu.dmg"
    if [[ "$edition" == lite ]]; then
      rm "$app/Contents/MacOS/xray"
      file="IranProxy-Lite-macOS-$cpu.dmg"
    fi
    test -x "$app/Contents/MacOS/sing-box"
    codesign --force --deep --sign - "$app"
    codesign --verify --deep --strict "$app"
    if ! hdiutil create -srcfolder "$dir" -volname IranProxy -format ULMO "$file"; then
      hdiutil create -ov -srcfolder "$dir" -volname IranProxy -format UDZO -imagekey zlib-level=9 "$file"
    fi
    hdiutil verify "$file"
    shasum -a 256 "$file"
  done
done
