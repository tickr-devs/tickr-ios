#!/bin/bash
# Films the turn of the Chart: the old and the new layout, with two and no study panes, slowed ten times, then at speed.
udid=$(xcrun simctl list devices available -j | python3 -c '
import json,re,sys
d=json.load(sys.stdin)["devices"]
v=lambda r:[int(x) for x in re.findall(r"\d+",r.split("SimRuntime.")[1])]
print(next(x["udid"] for r in sorted((r for r in d if ".iOS-" in r),key=v,reverse=True) for x in d[r] if re.search(r"^iPhone \d+$",x["name"])))')
xcrun simctl bootstatus "$udid" -b | tail -1
out="$RUNNER_TEMP/out"; mkdir -p "$out"
slow=com.apple.UIKit.SimulatorSlowMotionAnimationState
film() { # name old panes slow
  ( while true; do xcrun simctl spawn "$udid" notifyutil -s $slow "$4" -p $slow; sleep 3; done ) > "$out/$1-slow.log" 2>&1 &
  local keeper=$!
  xcrun simctl io "$udid" recordVideo --codec h264 --force "$out/$1.mp4" > "$out/$1-rec.log" 2>&1 &
  local rec=$!
  TEST_RUNNER_SWEEP_API=http://127.0.0.1:8776 TEST_RUNNER_OLD="$2" TEST_RUNNER_PANES="$3" TEST_RUNNER_SLOW="$4" xcodebuild test-without-building \
    -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" -derivedDataPath "$RUNNER_TEMP/dd" -destination "id=$udid" \
    -only-testing:TickrUITests/LayoutSweepUITests/testTurn -resultBundlePath "$out/$1.xcresult" CODE_SIGNING_ALLOWED=NO > "$out/$1.log" 2>&1
  echo "$1: $?"; grep -E "^TURN|error:" "$out/$1.log"
  kill -INT $rec; wait $rec; kill $keeper
  xcrun xcresulttool export attachments --path "$out/$1.xcresult" --output-path "$out/$1"
  rm -rf "$out/$1.xcresult"; ls -l "$out/$1.mp4"; uptime
}
gaps() { # name old zoom
  TEST_RUNNER_SWEEP_API=http://127.0.0.1:8776 TEST_RUNNER_OLD="$3" TEST_RUNNER_LAYOUT="$2" TEST_RUNNER_PANES=YES TEST_RUNNER_SLOW=0 TEST_RUNNER_TURNS=6 \
    xcodebuild test-without-building \
    -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" -derivedDataPath "$RUNNER_TEMP/dd" -destination "id=$udid" \
    -only-testing:TickrUITests/LayoutSweepUITests/testTurn CODE_SIGNING_ALLOWED=NO > "$out/$1.log" 2>&1
  f="$(xcrun simctl get_app_container "$udid" bot.tickr.ios data)/Documents/gaps.txt"
  { echo "$1"; cat "$f"; uptime; } | tee -a "$out/gaps.txt"; rm -f "$f"
}
gaps warm NO NO
gaps old YES NO
gaps new NO NO
gaps old YES NO
gaps new NO NO
gaps old-zoom YES ZOOM
gaps new-zoom NO ZOOM
film new-2 NO YES 1
exit 0
