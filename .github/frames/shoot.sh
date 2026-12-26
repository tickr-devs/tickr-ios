#!/bin/bash
# shoot.sh <device pattern> <test> <text size> <name>: one test in light and dark.
udid=$(xcrun simctl list devices available -j | python3 -c '
import json,re,sys
d=json.load(sys.stdin)["devices"]
v=lambda r:[int(x) for x in re.findall(r"\d+",r.split("SimRuntime.")[1])]
print(next(x["udid"] for r in sorted((r for r in d if ".iOS-" in r),key=v,reverse=True) for x in d[r] if re.search(sys.argv[1],x["name"])))' "$1")
xcrun simctl bootstatus "$udid" -b
[ -n "$3" ] && xcrun simctl ui "$udid" content_size "$3"
for look in ${6:-light dark}; do
  [ $(($(date +%s) - $(cat "$RUNNER_TEMP/began"))) -gt 4200 ] && { echo "$4 $look: no time left"; continue; }
  xcrun simctl ui "$udid" appearance $look
  out="$RUNNER_TEMP/out/$4-$look"; mkdir -p "$RUNNER_TEMP/out"
  TEST_RUNNER_SWEEP_API=http://127.0.0.1:8811/f/$([ "$5" = cut ] && echo "cut-$4-$look" || echo "${5:-many}") TEST_RUNNER_SWEEP_NAME="$4-$look" xcodebuild test-without-building \
    -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" -derivedDataPath "$RUNNER_TEMP/dd" -destination "id=$udid" \
    -only-testing:"TickrUITests/LayoutSweepUITests/$2" -resultBundlePath "$RUNNER_TEMP/$4-$look.xcresult" CODE_SIGNING_ALLOWED=NO > "$out.log" 2>&1
  echo "$4 $look: $?"; grep -E "error:|^ROOM" "$out.log"
  xcrun xcresulttool export attachments --path "$RUNNER_TEMP/$4-$look.xcresult" --output-path "$out"
  rm -rf "$RUNNER_TEMP/$4-$look.xcresult"
done
exit 0
