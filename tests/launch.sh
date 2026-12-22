#!/bin/bash
# Exercise the packaged page in WKWebView on a clean, hosted iPhone simulator.
set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
phones=[(runtime, d) for runtime, group in devices.items() if ".iOS-" in runtime
        for d in group if d["name"].startswith("iPhone")]
runtime,phone=max(phones, key=lambda pair: tuple(map(int,pair[0].split("iOS-")[1].split("-"))))
print(phone["name"],runtime,file=sys.stderr)
print(phone["udid"])
')
xcrun simctl boot "$device"
trap 'xcrun simctl shutdown "$device" || true' EXIT

xcodebuild -quiet -project Mongflix.xcodeproj -scheme Mongflix \
  -configuration Release -sdk iphonesimulator -destination "id=$device" \
  -derivedDataPath sim-build CODE_SIGNING_ALLOWED=NO build
simapp=sim-build/Build/Products/Release-iphonesimulator/Mongflix.app
cmp index.html "$simapp/WebAssets/index.html"
# Only this temporary simulator bundle uses an ad hoc signature.
codesign --force --sign - "$simapp"
xcrun simctl bootstatus "$device"
xcrun simctl install "$device" "$simapp"
xcrun simctl launch "$device" com.mongflix.custom
xcrun swiftc tests/CheckLaunch.swift -o "$RUNNER_TEMP/check-launch"
for attempt in 1 2 3 4 5; do
  sleep 4
  xcrun simctl io "$device" screenshot "$RUNNER_TEMP/launch.png"
  if "$RUNNER_TEMP/check-launch" "$RUNNER_TEMP/launch.png"; then
    echo "PASS iPhone simulator rendered the Mongflix passcode screen"
    exit 0
  fi
done
echo "::error::The passcode screen was not visible in the simulator."
exit 1
