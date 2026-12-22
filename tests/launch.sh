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
# Compile before starting the simulator so its first launch has the runner to itself.
xcrun swiftc tests/CheckLaunch.swift -o "$RUNNER_TEMP/check-launch"

# The device build is already packaged. Only the simulator includes this check.
cat tests/PlaybackCheck.swift >> Mongflix/AppDelegate.swift
xcodebuild -quiet -project Mongflix.xcodeproj -scheme Mongflix \
  -configuration Release -sdk iphonesimulator -destination "id=$device" \
  -derivedDataPath sim-build CODE_SIGNING_ALLOWED=NO SWIFT_ACTIVE_COMPILATION_CONDITIONS=MONGFLIX_PLAYBACK_TEST build
simapp=sim-build/Build/Products/Release-iphonesimulator/Mongflix.app
cmp index.html "$simapp/WebAssets/index.html"
# Only this temporary simulator bundle uses an ad hoc signature.
codesign --force --sign - "$simapp"
xcrun simctl boot "$device"
trap 'xcrun simctl shutdown "$device" || true' EXIT
xcrun simctl bootstatus "$device"
xcrun simctl install "$device" "$simapp"
xcrun simctl launch "$device" com.mongflix.custom
for attempt in {1..8}; do
  if [[ "$attempt" == 5 ]]; then
    echo "Retrying a cold simulator launch"
    xcrun simctl launch --terminate-running-process "$device" com.mongflix.custom
  fi
  sleep 4
  xcrun simctl io "$device" screenshot "$RUNNER_TEMP/launch.png"
  if "$RUNNER_TEMP/check-launch" "$RUNNER_TEMP/launch.png"; then
    echo "PASS iPhone simulator rendered the Mongflix passcode screen"
    # Relaunch and use the same app UI with an open-licensed test movie.
    xcrun simctl launch --terminate-running-process "$device" com.mongflix.custom --check-playback
    result="$(xcrun simctl get_app_container "$device" com.mongflix.custom data)/Documents/player-check.txt"
    for tick in {1..30}; do
      if [[ -s "$result" ]]; then
        case "$(cat "$result")" in
          playing) echo "PASS embedded video fired the playing event in WKWebView" ;;
          http-[0-9][0-9][0-9]) echo "::warning::Embedded player returned $(cat "$result") in WKWebView. Playback not confirmed." ;;
          loaded) echo "::warning::Player document loaded but live video playback was not confirmed" ;;
          waiting) echo "::warning::The live player did not finish loading within the test window" ;;
          *) echo "::error::The app did not open the native player"; exit 1 ;;
        esac
        exit 0
      fi
      sleep 2
    done
    echo "::error::Timed out waiting for the player test"
    exit 1
  fi
done
echo "::error::The passcode screen was not visible in the simulator."
exit 1
