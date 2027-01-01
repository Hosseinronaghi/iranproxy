#!/usr/bin/env bash
# Disposable GitHub-hosted AVD only. Never address a personal device.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
sdk="$ANDROID_HOME"
image='system-images;android-30;google_apis;x86_64'
if [[ -c /dev/kvm && ! -w /dev/kvm ]]; then
  sudo setfacl -m "u:$USER:rw" /dev/kvm
fi
"$sdk/cmdline-tools/latest/bin/sdkmanager" --install "emulator" "platform-tools" "$image" >/dev/null
echo no | "$sdk/cmdline-tools/latest/bin/avdmanager" create avd --name ip_upgrade --package "$image" --force
"$sdk/emulator/emulator" -avd ip_upgrade -port 5554 -no-window -no-audio -no-snapshot -no-boot-anim -no-metrics -gpu swiftshader_indirect -memory 2048 >"$RUNNER_TEMP/emulator.log" 2>&1 &
emu=$!
trap 'kill "$emu" 2>/dev/null || true' EXIT
device() { "$sdk/platform-tools/adb" -s emulator-5554 "$@"; }
for attempt in $(seq 1 120); do
  if ! kill -0 "$emu" 2>/dev/null; then tail -40 "$RUNNER_TEMP/emulator.log"; exit 1; fi
  if [[ "$(device shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then break; fi
  sleep 3
done
[[ "$(device shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]]
device shell getprop ro.product.cpu.abilist | grep -F arm64-v8a
pkg='org.iranproxy.iranproxy'
sdktools=$(dirname "$(find "$sdk/build-tools" -name apksigner | sort -V | tail -1)")
for name in IranProxy-Lite-arm64.apk IranProxy-arm64.apk; do
  for source in previous current; do
    "$sdktools/apksigner" verify --print-certs "$source/$name" >report.txt
    actual=$(awk '/certificate SHA-256 digest:/ {print $NF}' report.txt | sort -u)
    test "$actual" = "$(cat tool/android-cert.sha256)"
  done
  device install "previous/$name"
  device shell dumpsys package "$pkg" >before.txt
  first=$(grep -m1 'firstInstallTime=' before.txt)
  code=$(sed -nE 's/.*versionCode=([0-9]+).*/\1/p' before.txt | head -1)
  sleep 2
  device install -r "current/$name"
  device shell dumpsys package "$pkg" >after.txt
  test "$first" = "$(grep -m1 'firstInstallTime=' after.txt)"
  newer=$(sed -nE 's/.*versionCode=([0-9]+).*/\1/p' after.txt | head -1)
  test "$newer" -gt "$code"
  echo "PASS $name updated $code -> $newer without uninstalling"
  # Clean only this test app on this disposable AVD before the next edition.
  device uninstall "$pkg"
done
