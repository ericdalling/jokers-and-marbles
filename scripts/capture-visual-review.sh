#!/usr/bin/env bash
set -euo pipefail
mkdir -p visual-review
xcrun simctl list devices available -j > visual-review/devices.json
UDID=$(python3 - "$DEVICE" <<'PY'
import json,re,sys
kind=sys.argv[1]
devices=json.load(open("visual-review/devices.json"))["devices"]
prefix={"iphone":"iPhone","ipad":"iPad","tv":"Apple TV"}[kind]
matches=[d for runtime,ds in devices.items() for d in ds if d["name"].startswith(prefix) and d.get("isAvailable")]
if not matches: raise SystemExit("No available simulator for "+kind)
if kind == "tv":
    candidates = [(tuple(map(int, re.findall(r"\d+", runtime.rsplit("tvOS-", 1)[-1]))), device)
                  for runtime, group in devices.items() if "tvOS-" in runtime
                  for device in group if device.get("isAvailable") and device["name"] == "Apple TV 4K (3rd generation) (at 1080p)"]
    if not candidates: raise SystemExit("No available 1080p Apple TV 4K simulator")
    version, device = max(candidates, key=lambda candidate: candidate[0])
    print("Selected tvOS " + ".".join(map(str, version)) + " " + device["name"], file=sys.stderr)
    print(device["udid"])
else:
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
BUILD_SCHEME="$SCHEME"
BUILD_ACTION=build
VISUAL_BASELINE_WEB_DIST=""
if [[ "$DEVICE" == ipad ]]; then
  BUILD_SCHEME=JokersControllerVisualReview
  BUILD_ACTION=build-for-testing
  if [[ -d "${BASELINE_WEB_DIST:-}" ]]; then
    VISUAL_BASELINE_WEB_DIST="$BASELINE_WEB_DIST"
  fi
fi
VISUAL_DERIVED_DATA="${VISUAL_DERIVED_DATA:-/tmp/visual-build}"
if [[ "${VISUAL_SKIP_BUILD:-0}" != 1 ]]; then
  xcodebuild -project JokersAndMarbles.xcodeproj -scheme "$BUILD_SCHEME" -configuration Debug -destination "id=$UDID" -derivedDataPath "$VISUAL_DERIVED_DATA" CODE_SIGNING_ALLOWED=NO ASSETCATALOG_COMPILER_APPICON_NAME= VISUAL_BASELINE_WEB_DIST="$VISUAL_BASELINE_WEB_DIST" "$BUILD_ACTION" 2>&1 | tee visual-review/build.log
else
  echo "Using verified prebuilt simulator products from $VISUAL_DERIVED_DATA" | tee visual-review/build.log
fi
APP=$(find "$VISUAL_DERIVED_DATA/Build/Products" -name "$SCHEME.app" -type d | head -1)
test -n "$APP"
xcrun simctl install "$UDID" "$APP"
if [[ "$DEVICE" == tv ]]; then
  open -a "$DEVELOPER_DIR/Applications/Simulator.app" --args -CurrentDeviceUDID "$UDID"
fi
# Only an already-stopped application is a benign cleanup condition.
# During a capture, an unexpected exit is still a failed verification.
terminate_app() {
  local output status
  if output=$(xcrun simctl terminate "$UDID" "$BUNDLE" 2>&1); then
    return 0
  else
    status=$?
  fi
  printf '%s\n' "$output" >&2
  if [[ "$status" -eq 3 && "$output" == *"NSPOSIXErrorDomain, code=3"* && "$output" == *"found nothing to terminate"* ]]; then
    echo "Application already stopped; collecting exit diagnostics" >&2
    xcrun simctl spawn "$UDID" log show --last 3m --style compact --predicate "process == 'ReportCrash' OR eventMessage CONTAINS[c] '$BUNDLE'" >> "visual-review/$DEVICE-app-exits.log" 2>&1 || true
    if [[ "${1:-}" == cleanup ]]; then
      return 0
    fi
    echo "Application exited before expected termination" >&2
  fi
  return "$status"
}
capture_screenshot() {
  local output="$1"
  local attempt attempts=3
  if [[ "$DEVICE" == tv ]]; then
    attempts=15
  fi
  for ((attempt=1; attempt<=attempts; attempt++)); do
    echo "Capturing $output (attempt $attempt)"
    if xcrun simctl io "$UDID" screenshot "$output" && [[ -s "$output" ]]; then
      # tvOS may accept launches while its startup logo still covers the app.
      # The game's full-screen textured backdrop is substantially larger.
      if [[ "$DEVICE" != tv ]] || [[ "$(wc -c < "$output")" -gt 100000 ]]; then
        return 0
      fi
      echo "Waiting for tvOS to present the app"
    fi
    sleep 5
  done
  echo "Screenshot capture failed: $output" >&2
  xcrun simctl list devices booted >&2
  return 1
}
if [[ "$DEVICE" == tv ]]; then
  open -a "$DEVELOPER_DIR/Applications/Simulator.app" --args -CurrentDeviceUDID "$UDID"
  export JOKERS_VERIFY_TV_BOARD="$RUNNER_TEMP/verify-tv-board"
  xcrun swiftc scripts/verify-tv-board.swift -o "$JOKERS_VERIFY_TV_BOARD"
  # A booted simulator can still display the system startup overlay. Verify the
  # public board in actual pixels before launching the connected movement fixture.
  preflight_tv_board() {
    xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players 4 || return 1
    for attempt in {1..8}; do
      if xcrun simctl io "$UDID" screenshot visual-review/tv-preflight.png &&
         "$JOKERS_VERIFY_TV_BOARD" visual-review/tv-preflight.png; then
        terminate_app || return $?
        return 0
      fi
      sleep 3
    done
    return 1
  }
  if ! preflight_tv_board; then
    xcrun simctl shutdown "$UDID"
    xcrun simctl boot "$UDID"
    xcrun simctl bootstatus "$UDID" -b
    preflight_tv_board
  fi
fi
if [[ "$DEVICE" == iphone || "$DEVICE" == ipad || "$DEVICE" == tv ]]; then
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
    if [[ "$result" -ne 0 ]]; then
      terminate_app cleanup || result=1
    else
      terminate_app || result=1
    fi
    return "$result"
  }
  if [[ "$DEVICE" != iphone ]]; then
    URL_FILE="$DATA/Library/Caches/browser-fixture-url.txt"
    export JOKERS_CAPTURE_DEVICE="$UDID"
    export JOKERS_CAPTURE_CACHE="$DATA/Library/Caches"
    export JOKERS_CAPTURE_DIR="$PWD/visual-review/movement"
    run_browser_fixture movement-native.spec.ts --movement-review
  fi
fi
if [[ "$DEVICE" == iphone ]]; then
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
  terminate_app
fi
for N in 4 5 6; do
  xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players "$N"
  sleep 8
  capture_screenshot "visual-review/$DEVICE-gameplay-$N.png"
  terminate_app
done
if [[ "$DEVICE" == ipad ]]; then
  # Isolate XCTest from preceding fixtures without rebuilding native products.
  echo "Resetting iPad application and simulator state before host visual tests"
  xcrun simctl uninstall "$UDID" "$BUNDLE"
  xcrun simctl shutdown "$UDID"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b
  xcrun simctl install "$UDID" "$APP"
  if [[ -n "$VISUAL_BASELINE_WEB_DIST" ]]; then
    TEST_BUNDLE=$(find "$VISUAL_DERIVED_DATA/Build/Products" -name 'JokersControllerVisualTests.xctest' -type d | head -1)
    test -n "$TEST_BUNDLE"
    touch "$TEST_BUNDLE/baseline-enabled"
  fi
  result_path=/tmp/ipad-host-visual.xcresult
  test_result=0
  xcodebuild -project JokersAndMarbles.xcodeproj -scheme "$BUILD_SCHEME" -configuration Debug -destination "id=$UDID" \
    -derivedDataPath "$VISUAL_DERIVED_DATA" -resultBundlePath "$result_path" -parallel-testing-enabled NO \
    test-without-building 2>&1 | tee visual-review/ipad-host-tests.log || test_result=$?
  xcrun xcresulttool export attachments --path "$result_path" --output-path visual-review/ipad-host
  test "$test_result" -eq 0
fi
if [[ "$DEVICE" == tv ]]; then
  xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players 6 --card-face-review
  sleep 8
  capture_screenshot "visual-review/tv-card-face.png"
  terminate_app
  if [[ "${VISUAL_TV_BASELINE:-false}" == true || -f Apps/Shared/BaselinePremiumCardView.generated.swift ]]; then
    xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players 6 --card-face-review --baseline-card-face
    sleep 8
    capture_screenshot "visual-review/tv-card-face-before.png"
    terminate_app
  fi
  xcrun simctl launch "$UDID" "$BUNDLE" --visual-review --players 6 --long-names
  sleep 8
  capture_screenshot "visual-review/tv-gameplay-long-names.png"
  terminate_app
  xcrun simctl launch "$UDID" "$BUNDLE" --host-lobby
  sleep 8
  capture_screenshot "visual-review/tv-lobby.png"
  terminate_app
fi
xcrun simctl launch "$UDID" "$BUNDLE"
sleep 8
capture_screenshot "visual-review/$DEVICE-landing.png"
terminate_app
printf '%s\n' "$GITHUB_SHA" > visual-review/commit.txt
