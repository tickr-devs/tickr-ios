#!/bin/bash
# run.sh build|iphone|ipad|mac: one part of the rules walk.
# SRC: tickr-ios checkout; BOT: tickr-bot checkout; OUT: folder for frames and logs; TICKR: the bot's command.
set -u; SRC=$(cd "$SRC" && pwd); BOT=$(cd "$BOT" && pwd); mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd); TICKR=${TICKR:-$BOT/.venv/bin/tickr}
HERE=$(cd "$(dirname "$0")" && pwd); part=$1; API=http://127.0.0.1:8786; L=$OUT/logs; mkdir -p "$L"
U=(-project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour"); DD=$OUT/../rules-walk-dd; bad=0
if [ $part = build ]; then cd "$SRC"; T=apps/ios/Tests/TickrUITests/ScreenTourUITests.swift
  grep -q testCardStates $T || cat "$HERE/rules-walk-uitests.swift" >> $T
  xcodebuild build-for-testing "${U[@]}" -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" > "$L/build.log" 2>&1; c=$?
  grep -E "error:|\*\* " "$L/build.log" | sort -u; exit $c; fi
code() { curl -s -m5 -o /dev/null -w '%{http_code}' $API/settings/values; }
sim=; demo=; proxy=; face=; video=; shots=
begin() { ( cd "$BOT" && exec "$TICKR" demo >> "$L/demo.log" 2>&1 ) & demo=$!; for i in $(seq 180); do [ "$(code)" = 200 ] && break; sleep 1; done; echo "demo answers $(code)"; }
end() { [ -n "$demo" ] && kill -INT $demo 2>/dev/null; demo=; for i in $(seq 40); do [ "$(code)" = 000 ] && break; sleep 2; done; }
quiet() { for p in $shots $proxy; do kill $p 2>/dev/null; done; [ -n "$video" ] && kill -INT $video 2>/dev/null && sleep 4; shots=; proxy=; video=; }
trap 'quiet; [ -n "$face" ] && kill $face 2>/dev/null; end; [ -n "$sim" ] && xcrun simctl shutdown $sim' EXIT
fresh() { end; [ "$(code)" = 000 ] || { echo "port 8786 taken"; exit 5; }; begin; [ "$(code)" = 200 ] || exit 6; }
if [ $part = mac ]; then O=$OUT/mac; mkdir -p "$O"; cp "$HERE/rules-walk-mac-page.swift" "$SRC/apps/macos/Tests/ZZRulesPageTests.swift"; fresh; cd "$SRC/apps/macos"
  swift build --build-tests > "$L/mac-build.log" 2>&1 || { grep error: "$L/mac-build.log" | sort -u; exit 1; }
  for l in en es; do RULES_PAGE_OUT=$O RULES_PAGE_LANG=$l swift test --skip-build --filter ZZRulesPageTests > "$L/mac-$l.log" 2>&1 || bad=1
    grep -E '✘|error:|Test run with' "$L/mac-$l.log"; done; ls "$O"; exit $bad; fi
sim=rules-check-$part; cd "$SRC"
t() { l=$1; O=$OUT/$l; TEST_RUNNER_TOUR_API=$2 TEST_RUNNER_TOUR_LANGUAGE=$3 TEST_RUNNER_WALK_KIND=$4 TEST_RUNNER_WALK_OUT=$O \
  xcodebuild test-without-building "${U[@]}" -destination "platform=iOS Simulator,name=$sim" -derivedDataPath "$DD" -resultBundlePath "$OUT/$l.xcresult" -only-testing:TickrUITests/ScreenTourUITests/$5 > "$L/$l.log" 2>&1; c=$?
  grep -E "error:|skipped|\*\* |Test Case.*(passed|failed)" "$L/$l.log" | sort -u | cut -c1-400; [ -e "$O/steps.txt" ] && cat "$O/steps.txt"; return $c; }
film() { xcrun simctl io $sim recordVideo --codec h264 --force "$1/video.mp4" >/dev/null 2>&1 & video=$!; }
look() { xcrun simctl ui $sim content_size $1; xcrun simctl ui $sim appearance $2; }
xcrun simctl boot $sim; xcrun simctl bootstatus $sim >/dev/null; look large light
for i in 1 2 3 4 5 6; do xcrun simctl spawn $sim notifyutil -s com.apple.BiometricKit.enrollmentChanged 1; xcrun simctl spawn $sim notifyutil -p com.apple.BiometricKit.enrollmentChanged; sleep 3; done
( while :; do ls "$OUT"/*/face-off >/dev/null 2>&1 || xcrun simctl spawn $sim notifyutil -p com.apple.BiometricKit_Sim.pearl.match; sleep 2; done ) >/dev/null 2>&1 & face=$!
if [ $part = ipad ]; then for c in light-en dark-es; do O=$OUT/ipad-$c; mkdir -p "$O"; fresh; look large ${c%-*}; film "$O"
  echo "##### ipad $c"; t ipad-$c $API ${c#*-} wide testWideRules || bad=1; quiet; done; exit $bad; fi
[ "${ONLY:-}" = again ] || { echo "##### testTradingRules"; mkdir -p "$OUT/repo"; fresh; t repo $API en - testTradingRules || bad=1; }
[ "${ONLY:-}" = again ] || { echo "##### menu row"; mkdir -p "$OUT/row"; fresh; t row $API en row testRulesRow || bad=1; }
echo "##### card states, saves delayed 12 s"; O=$OUT/states; mkdir -p "$O"; fresh
python3 "$HERE/rules-walk-slow-proxy.py" 12 > "$L/proxy.log" 2>&1 & proxy=$!
( while :; do if [ -e "$O/burst" ]; then n=$(cat "$O/burst" 2>/dev/null); xcrun simctl io $sim screenshot "$O/$n-$(python3 -c 'import time;print(int(time.time()*1000))').png" >/dev/null 2>&1; else sleep 0.1; fi; done ) & shots=$!
film "$O"; t states http://127.0.0.1:8788 en states testCardStates & run=$!
while kill -0 $run 2>/dev/null; do
  [ -e "$O/stop-demo" ] && { rm "$O/stop-demo"; end; echo "demo stopped"; }
  [ -e "$O/start-demo" ] && { rm "$O/start-demo"; begin; echo ready > "$O/demo-ready"; }
  sleep 1; done; wait $run || bad=1; quiet
[ "${ONLY:-}" = again ] && exit $bad
for c in largest-light-en largest-dark-es normal-light-en; do IFS=- read -r k l lang <<< "$c"; mkdir -p "$OUT/$c"; fresh
  [ $k = largest ] && z=accessibility-extra-extra-extra-large || z=large; look $z $l
  echo "##### $c"; t $c $API $lang $k testFigureLayout || bad=1; done; exit $bad
