#!/bin/bash
# Captures every app screen from the Simulator with no taps, using the DEBUG showcase launch
# arguments (App/Features/Debug/Showcase.swift) on a throwaway store: the Simulator's own save is
# never touched. Used for UI review, Dynamic Type checks and the App Store screenshots.
#
#   scripts/showcase.sh [out-dir] [content-size]
#   scripts/showcase.sh build/review/ax accessibility-extra-extra-large
#   DEVICE="iPhone 17 Pro Max" scripts/showcase.sh build/appstore
#
# Set SKIP_BUILD=1 to reuse the last build in build/sim.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/showcase}"
SIZE="${2:-}"
export DEVICE="${DEVICE:-iPhone 17 Pro}"
BUNDLE=com.ethanjones.nightstand

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, os, sys
devices = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in devices if "iOS" in r), reverse=True)
print(next(d["udid"] for r in runtimes for d in devices[r] if d["name"] == os.environ["DEVICE"]))')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

if [ "${SKIP_BUILD:-0}" != 1 ]; then
  xcodebuild -scheme Nightstand -destination "id=$UDID" -derivedDataPath build/sim build -quiet
fi
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/Nightstand.app
if [ -n "$SIZE" ]; then xcrun simctl ui "$UDID" content_size "$SIZE"; fi
mkdir -p "$OUT"

# shot <file> <preset> [screen] [seconds to wait]
shot() {
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  local args=(-showcase "$2")
  if [ -n "${3:-}" ]; then args+=(-screen "$3"); fi
  xcrun simctl launch "$UDID" "$BUNDLE" "${args[@]}" >/dev/null
  sleep "${4:-4}"
  xcrun simctl io "$UDID" screenshot "$OUT/$1.png" >/dev/null 2>&1
  echo "✓ $OUT/$1.png"
}

shot onboarding fresh "" 6
shot onboarding-window fresh window
shot onboarding-standby fresh standBy 6
shot onboarding-screentime fresh screenTime
shot home grown
shot night night
shot morning morning "" 12
shot world grown world
shot log grown log
shot settings grown settings
shot tips grown tips 5

xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
if [ -n "$SIZE" ]; then xcrun simctl ui "$UDID" content_size large; fi
