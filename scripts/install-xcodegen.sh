#!/usr/bin/env bash
set -euo pipefail

VERSION="${XCODEGEN_VERSION:-2.49.0}"
SHA256="${XCODEGEN_SHA256:-ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53}"
INSTALL_ROOT="${RUNNER_TOOL_CACHE:-$HOME/.cache}/xcodegen/$VERSION"
ARCHIVE="$INSTALL_ROOT/xcodegen.zip"
BIN="$INSTALL_ROOT/xcodegen/bin/xcodegen"

if [[ ! -x "$BIN" ]]; then
  mkdir -p "$INSTALL_ROOT"
  curl --fail --location --retry 3 --silent --show-error \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip" \
    --output "$ARCHIVE"
  printf '%s  %s\n' "$SHA256" "$ARCHIVE" | shasum -a 256 --check
  ditto -x -k "$ARCHIVE" "$INSTALL_ROOT"
  test -x "$BIN"
fi

echo "$INSTALL_ROOT/xcodegen/bin" >> "${GITHUB_PATH:-/dev/null}"
"$BIN" --version
