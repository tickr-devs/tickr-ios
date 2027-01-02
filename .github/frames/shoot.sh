#!/bin/bash
# shoot.sh <device pattern> <test> <language> <look> <name>: one test, its pictures and a film.
udid=$(xcrun simctl list devices available -j | python3 -c '
import json,re,sys
d=json.load(sys.stdin)["devices"]
v=lambda r:[int(x) for x in re.findall(r"\d+",r.split("SimRuntime.")[1])]
print(next(x["udid"] for r in sorted((r for r in d if ".iOS-" in r),key=v,reverse=True) for x in d[r] if re.search(sys.argv[1],x["name"])))' "$1")
curl -sf -m 10 http://127.0.0.1:8776/status > /dev/null || {
  (cd bot && uv run --no-sync tickr demo >> "$RUNNER_TEMP/demo.log" 2>&1 &)
  for _ in $(seq 60); do curl -sf -m 5 http://127.0.0.1:8776/status > /dev/null && break; sleep 1; done
}
[ -n "$udid" ] || { echo "no simulator fits $1"; exit 0; }
xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl ui "$udid" appearance "$4"
out="$RUNNER_TEMP/out/$5"; mkdir -p "$out"
xcrun simctl io "$udid" recordVideo --codec h264 --force "$out/film.mp4" > /dev/null 2>&1 &
film=$!
TEST_RUNNER_FRAMES_SESSION="$5" TEST_RUNNER_FRAMES_LANGUAGE="$3" TEST_RUNNER_TOUR_LANGUAGE="$3" xcodebuild test-without-building \
  -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" -derivedDataPath "$RUNNER_TEMP/dd" -destination "id=$udid" \
  -only-testing:"TickrUITests/${TICKR_CLASS:-LayoutSweepUITests}/$2" -resultBundlePath "$RUNNER_TEMP/$5.xcresult" CODE_SIGNING_ALLOWED=NO > "$out/test.log" 2>&1
echo "== $5: $?"
kill -INT $film; wait $film
grep -E "^(AT|SAY)|error:" "$out/test.log"
curl -s "http://127.0.0.1:8811/$5/__log" | tee "$out/bot-log.json"; echo
for n in 1 2 3 4 41 5 6 7 9 10; do echo "$n $(curl -s "http://127.0.0.1:8795/$5-$n/__log")"; done >> "$out/bot-log.json"
xcrun xcresulttool export attachments --path "$RUNNER_TEMP/$5.xcresult" --output-path "$out/pictures"
find "$out/pictures" -name "*.mp4" -exec rm {} +
exit 0
