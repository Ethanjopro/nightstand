#!/bin/bash
# App Store screenshots at 6.9″ (1320×2868 portrait, 2868×1320 StandBy landscape): the one iPhone
# size App Store Connect requires; it scales them down for smaller iPhones. Portrait screens come
# from the Simulator through the DEBUG showcase (scripts/showcase.sh, a throwaway store). StandBy
# can't run in the Simulator, so its frames are rendered from the Live Activity's own view
# (SceneRenderer "store").
#
#   scripts/app-store-screenshots.sh      → build/appstore/01-standby.png …
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=build/appstore
export DEVICE="iPhone 17 Pro Max"
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, os, sys
devices = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in devices if "iOS" in r), reverse=True)
print(next(d["udid"] for r in runtimes for d in devices[r] if d["name"] == os.environ["DEVICE"]))')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

rm -rf "$OUT" && mkdir -p "$OUT/raw"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 --dataNetwork wifi
scripts/showcase.sh "$OUT/raw"
xcrun simctl status_bar "$UDID" clear
(cd Packages/NightstandKit && swift run SceneRenderer "$PWD/../../$OUT/raw" store)

# The order they appear in on the App Store: StandBy first, because it's the point.
n=1
for name in store-standby home morning world onboarding-standby night store-standby-red; do
  cp "$OUT/raw/$name.png" "$OUT/$(printf %02d $n)-$name.png"
  n=$((n + 1))
done
for f in "$OUT"/0*.png; do
  sips -g pixelWidth -g pixelHeight "$f" | awk -v f="$(basename "$f")" '/pixel/ {d[$1]=$2} END {print f, d["pixelWidth:"] "×" d["pixelHeight:"]}'
done
