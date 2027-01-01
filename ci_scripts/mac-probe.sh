#!/bin/bash
# Probe: what the test machine of a "Test - macOS" action can show.
here=$(cd "$(dirname "$0")" && pwd)
key=$FRAMES_TOKEN; unset FRAMES_TOKEN
export RUNNER_TEMP=$(mktemp -d); out=$RUNNER_TEMP/out; mkdir -p "$out"
{
  echo "user $(whoami), console $(stat -f %Su /dev/console), session $(launchctl managername)"
  sw_vers; system_profiler SPDisplaysDataType; sysctl hw.ncpu hw.memsize; ls -la "$here"
} > "$out/machine.txt" 2>&1
screencapture -x "$out/desk.png" > "$out/capture.txt" 2>&1; echo "capture $?" >> "$out/capture.txt"
cd "$RUNNER_TEMP" && git clone -q --depth 1 -b "$CI_BRANCH" https://github.com/tickr-devs/tickr-ios.git code > "$out/clone.txt" 2>&1
cd code && {
  swift apps/scripts/largest-display-mode.swift > "$out/display-mode.txt" 2>&1
  python3 .github/frames/bot.py > "$out/bot.log" 2>&1 & bot=$!
  perl -e 'alarm 900; exec @ARGV' bash .github/frames/mac.sh > "$out/mac.txt" 2>&1
  kill $bot
}
FRAMES_TOKEN=$key bash "$here/send.sh" "$out" "mac-$CI_BUILD_NUMBER-before"
exit 0
