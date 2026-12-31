#!/bin/bash
# Probe, never merged: can this machine take pictures. The exit code is 64 plus a bit for each thing that works.
cd "$(dirname "$0")/.."
pins=xcshareddata/swiftpm/Package.resolved
mkdir -p "$(dirname "Tickr.xcworkspace/$pins")"
cp "apps/ios/Tickr.xcodeproj/project.xcworkspace/$pins" "Tickr.xcworkspace/$pins"
export RUNNER_TEMP=$(mktemp -d)
bits=0
yes() { bits=$((bits + $1)); echo "works: $2"; }
limit() { local s=$1; shift; perl -e 'alarm shift; exec @ARGV' "$s" "$@"; }
if [ "$CI_PRODUCT_PLATFORM" = iOS ]; then
  pip3 --version; python3 --version; which brew uv
  curl -LsSf https://astral.sh/uv/install.sh | sh; export PATH="$HOME/.local/bin:$PATH"
  git clone -q --depth 1 https://github.com/tickr-devs/tickr-bot.git bot
  (cd bot && uv sync --frozen --python 3.12) && yes 1 "the bot installs"
  (cd bot && uv run --no-sync tickr demo --build-fixture)
  (cd bot && uv run --no-sync tickr demo > "$RUNNER_TEMP/demo.log" 2>&1 &)
  for _ in $(seq 60); do curl -sf http://127.0.0.1:8776/status > /dev/null && { yes 2 "the demo day answers"; break; }; sleep 1; done
  python3 .github/frames/bot.py > "$RUNNER_TEMP/bot.log" 2>&1 &
  xcrun simctl list devices available
  xcodebuild build-for-testing -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$RUNNER_TEMP/dd" CODE_SIGNING_ALLOWED=NO > "$RUNNER_TEMP/build.log" 2>&1 \
    && yes 4 "the build" || tail -40 "$RUNNER_TEMP/build.log"
  limit 900 bash .github/frames/shoot.sh "^iPhone \\d+$" testSheetHeading en light probe > "$RUNNER_TEMP/shoot.log" 2>&1
  tail -40 "$RUNNER_TEMP/shoot.log"
  grep -q "== probe: 0" "$RUNNER_TEMP/shoot.log" && yes 8 "the UI test"
  [ "$(find "$RUNNER_TEMP/out/probe/pictures" -name '*.png' -size +50k | wc -l)" -ge 3 ] && yes 16 "pictures"
  [ -n "$(find "$RUNNER_TEMP/out/probe" -name film.mp4 -size +50k)" ] && yes 32 "film"
else
  swift apps/scripts/largest-display-mode.swift && yes 1 "a display"
  python3 .github/frames/bot.py > "$RUNNER_TEMP/bot.log" 2>&1 &
  limit 1200 bash .github/frames/mac.sh > "$RUNNER_TEMP/mac.log" 2>&1; tail -40 "$RUNNER_TEMP/mac.log"
  picture=$RUNNER_TEMP/out/mac-strip-dark/20.png
  ls -la "$RUNNER_TEMP/out/mac-strip-dark" | tail -4
  [ -s "$picture" ] && yes 2 "the screen is captured"
  [ -n "$(find "$picture" -size +300k)" ] && yes 4 "something is on it"
  grep -qiE "not allowed|not authori|error" "$RUNNER_TEMP/mac.log" || yes 8 "System Events obeys"
  limit 1200 xcodebuild -workspace Tickr.xcworkspace -scheme "Tickr macOS" -destination "platform=macOS" -derivedDataPath "$RUNNER_TEMP/dd" \
    -resultBundlePath "$RUNNER_TEMP/ui.xcresult" -only-testing:TickrUITests/TickrUITests/testRiskShowsTheBrokerAccount CODE_SIGN_IDENTITY=- test > "$RUNNER_TEMP/ui.log" 2>&1 \
    && yes 16 "the Mac UI test"
  tail -40 "$RUNNER_TEMP/ui.log"
fi
echo "bits: $bits"
exit $((64 + bits))
