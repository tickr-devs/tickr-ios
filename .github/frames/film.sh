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
  TEST_RUNNER_SWEEP_API=http://127.0.0.1:8776 TEST_RUNNER_OLD="$2" TEST_RUNNER_PANES="$3" xcodebuild test-without-building \
    -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" -derivedDataPath "$RUNNER_TEMP/dd" -destination "id=$udid" \
    -only-testing:TickrUITests/LayoutSweepUITests/testTurn -resultBundlePath "$out/$1.xcresult" CODE_SIGNING_ALLOWED=NO > "$out/$1.log" 2>&1
  echo "$1: $?"; grep -E "^TURN|error:" "$out/$1.log"
  kill -INT $rec; wait $rec; kill $keeper
  xcrun xcresulttool export attachments --path "$out/$1.xcresult" --output-path "$out/$1"
  rm -rf "$out/$1.xcresult"; ls -l "$out/$1.mp4"; uptime
}
film old-2 YES YES 1
film new-2 NO YES 1
film old-0 YES NO 1
film new-0 NO NO 1
film new-2-speed NO YES 0
film old-2-speed YES YES 0
exit 0
