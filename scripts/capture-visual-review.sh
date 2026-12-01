#!/usr/bin/env bash
set -euo pipefail
mkdir -p visual-review
xcrun simctl list devices available -j > visual-review/devices.json
UDID=$(python3 - "$DEVICE" <<'PY'
import json,sys
kind=sys.argv[1]
devices=json.load(open("visual-review/devices.json"))["devices"]
prefix={"iphone":"iPhone","ipad":"iPad","tv":"Apple TV"}[kind]
matches=[d for runtime,ds in devices.items() for d in ds if d["name"].startswith(prefix) and d.get("isAvailable")]
if not matches: raise SystemExit("No available simulator for "+kind)
print(matches[-1]["udid"])
PY
)
if [[ "$DEVICE" == tv ]]; then
  SCHEME=JokersTV
  BUNDLE=com.ericdalling.jokersandmarbles.tv
else
  SCHEME=JokersController
  BUNDLE=com.ericdalling.jokersandmarbles.controller
fi
xcrun simctl boot "$UDID" || xcrun simctl list devices booted | grep -F "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcodebuild -project JokersAndMarbles.xcodeproj -scheme "$SCHEME" -configuration Debug -destination "id=$UDID" -derivedDataPath /tmp/visual-build CODE_SIGNING_ALLOWED=NO ASSETCATALOG_COMPILER_APPICON_NAME= build 2>&1 | tee visual-review/build.log
APP=$(find /tmp/visual-build/Build/Products -name "$SCHEME.app" -type d | head -1)
test -n "$APP"
xcrun simctl install "$UDID" "$APP"
capture_screenshot() {
  local output="$1"
  local attempt
  for attempt in 1 2 3; do
    echo "Capturing $output (attempt $attempt)"
    if xcrun simctl io "$UDID" screenshot "$output" && [[ -s "$output" ]]; then
      return 0
    fi
    sleep 3
  done
  echo "Screenshot capture failed: $output" >&2
  xcrun simctl list devices booted >&2
  return 1
}
if [[ "$DEVICE" == iphone ]]; then
  DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
  URL_FILE="$DATA/Documents/browser-fixture-url.txt"
  run_browser_fixture() {
    local spec="$1"
    shift
    rm -f "$URL_FILE" || return 1
    xcrun simctl launch "$UDID" "$BUNDLE" --browser-integration "$@" || return 1
    for ((attempt=0; attempt<30; attempt++)); do
      [[ -s "$URL_FILE" ]] && break
      sleep 1
    done
    local result=0
    if [[ -s "$URL_FILE" ]]; then
      (
        cd Web/Controller
        export JOKERS_NATIVE_FIXTURE="$(cat "$URL_FILE")"
        export JOKERS_TEST_CHROMIUM="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        npm run test:e2e -- "$spec" || {
          cp -R test-results "../../visual-review/browser-test-results-${JOKERS_FIXTURE_RULES:-smoke}"
          exit 1
        }
      ) || result=1
    else
      echo "Browser simulator fixture did not publish a join URL" >&2
      result=1
    fi
    xcrun simctl terminate "$UDID" "$BUNDLE" || result=1
    return "$result"
  }
  browser_result=0
  run_browser_fixture "/native[.]spec[.]ts$" || browser_result=1
  JOKERS_FIXTURE_RULES=classic run_browser_fixture six-native.spec.ts --six-browser-seats || browser_result=1
  JOKERS_FIXTURE_RULES=voorhees run_browser_fixture six-native.spec.ts --six-browser-seats --voorhees || browser_result=1
  test "$browser_result" -eq 0
  HOST_READY="$DATA/Documents/native-host-ready.txt"
  rm -f "$HOST_READY"
  xcrun simctl launch "$UDID" "$BUNDLE" --host-and-play-integration
  for ((attempt=0; attempt<40; attempt++)); do
    [[ -s "$HOST_READY" ]] && break
    sleep 1
  done
  if [[ ! -s "$HOST_READY" ]]; then
    echo "Embedded controller did not authenticate its local seat" >&2
    xcrun simctl io "$UDID" screenshot visual-review/iphone-embedded-host-failure.png || true
    xcrun simctl spawn "$UDID" log show --last 3m --info \
      --predicate 'subsystem == "com.ericdalling.jokersandmarbles.browser"' > visual-review/embedded-host.log || true
    cat visual-review/embedded-host.log
    exit 1
  fi
  capture_screenshot "visual-review/iphone-embedded-host-lobby.png"
  xcrun simctl terminate "$UDID" "$BUNDLE"
fi
for N in 4 5 6; do
  xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players "$N"
  sleep 8
  capture_screenshot "visual-review/$DEVICE-gameplay-$N.png"
  xcrun simctl terminate "$UDID" "$BUNDLE"
done
if [[ "$DEVICE" == ipad ]]; then
  capture_ipad_host() {
    local prefix="$1"
    local ready orientation seats output attempt
    ready="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Documents/native-host-ready.txt"
    for orientation in portrait landscape; do
      for seats in 4 5 6; do
        rm -f "$ready"
        xcrun simctl launch "$UDID" "$BUNDLE" --visual-host --players "$seats" "--$orientation" --long-names
        for ((attempt=0; attempt<70; attempt++)); do
          [[ -s "$ready" ]] && break
          sleep 1
        done
        if [[ ! -s "$ready" ]]; then
          echo "iPad host seat did not authenticate for $prefix with $seats seats in $orientation" >&2
          capture_screenshot "visual-review/$prefix-$seats-$orientation-failure.png" || true
          xcrun simctl spawn "$UDID" log show --last 4m --info \
            --predicate '(subsystem == "com.ericdalling.jokersandmarbles.browser") OR (process == "JokersController" AND eventMessage CONTAINS[c] "orientation")' > visual-review/ipad-host.log || true
          cat visual-review/ipad-host.log
          return 1
        fi
        sleep 3
        output="visual-review/$prefix-$seats-$orientation.png"
        capture_screenshot "$output"
        python3 - "$output" "$orientation" <<'PYTHON'
import struct, sys
with open(sys.argv[1], "rb") as image:
    width, height = struct.unpack(">II", image.read(24)[16:])
if (width > height) != (sys.argv[2] == "landscape"):
    raise SystemExit(f"iPad screenshot has the wrong orientation: {width}x{height}")
PYTHON
        xcrun simctl terminate "$UDID" "$BUNDLE"
      done
    done
  }
  capture_ipad_host ipad-host
  if [[ -d "${BASELINE_WEB_DIST:-}" ]]; then
    # The host shell is shared between both captures. Swap only the bundled browser
    # build to compare the same native host route, game seed and viewport.
    rsync -a --delete "$BASELINE_WEB_DIST/" "$APP/BrowserController/"
    xcrun simctl install "$UDID" "$APP"
    capture_ipad_host ipad-host-before
  fi
fi
if [[ "$DEVICE" == tv ]]; then
  xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players 6 --long-names
  sleep 8
  capture_screenshot "visual-review/tv-gameplay-long-names.png"
  xcrun simctl terminate "$UDID" "$BUNDLE"
  xcrun simctl launch "$UDID" "$BUNDLE" --host-lobby
  sleep 8
  capture_screenshot "visual-review/tv-lobby.png"
  xcrun simctl terminate "$UDID" "$BUNDLE"
fi
xcrun simctl launch "$UDID" "$BUNDLE"
sleep 8
capture_screenshot "visual-review/$DEVICE-landing.png"
xcrun simctl terminate "$UDID" "$BUNDLE"
printf '%s\n' "$GITHUB_SHA" > visual-review/commit.txt
