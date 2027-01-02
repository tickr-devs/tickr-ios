#!/bin/bash
# The Mac app's own window without a link to the pretend bot (link_server.py), light and dark.
out="$RUNNER_TEMP/out"; mkdir -p "$out"
python3 .github/frames/link_server.py > "$RUNNER_TEMP/link.log" 2>&1 &
cd apps/macos && swift build --product TickrMac > "$out/build.log" 2>&1 || { tail -40 "$out/build.log"; exit 1; }
bin="$(swift build --show-bin-path)"; app="build/Frames.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TickrMac" "$app/Contents/MacOS/"; cp -R "$bin"/*.bundle "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleName</key><string>Tickr</string><key>CFBundleIdentifier</key><string>bot.tickr.mac.frames</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array><key>CFBundleExecutable</key><string>TickrMac</string><key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/><key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict></dict></plist>
P
base=http://127.0.0.1:8795
# Only the app's window: a system question of the machine may lie over the screen.
cat > "$RUNNER_TEMP/window.swift" <<'S'
import CoreGraphics
let owner = Int32(CommandLine.arguments[1])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for window in windows where window[kCGWindowOwnerPID as String] as? Int32 == owner && window[kCGWindowLayer as String] as? Int == 0 {
  print(window[kCGWindowNumber as String] as? Int ?? 0)
  break
}
S
swiftc -o "$RUNNER_TEMP/window" "$RUNNER_TEMP/window.swift" || exit 1
shot() {
  window="$("$RUNNER_TEMP/window" "$pid")"
  screencapture -x -o ${window:+-l "$window"} "$dir/$1.png"
}
turn() { curl -s "$base/$name/__$1" > /dev/null; sleep "$2"; }
# Every state of the shown screen: before, silent, up, unknown, up, without a connection, up.
states() {
  shot "$1-0-up"; turn silent 7; shot "$1-1-silent"; turn up 8; shot "$1-2-up"; turn unknown 7; shot "$1-3-unknown"
  turn up 8; turn down 4; shot "$1-4-connecting"; sleep 25; shot "$1-5-down"; turn up 20; shot "$1-6-up"
}
# The change itself, picture after picture: the message comes, the cards glide.
glide() {
  shot "glide-0-up"; turn silent 0; end=$((SECONDS + 9)); n=100
  while [ $SECONDS -lt $end ]; do shot "glide-1-silent-$n"; n=$((n + 1)); done
  turn up 8; shot "glide-2-up"; turn down 4; shot "glide-3-connecting"; sleep 30; shot "glide-4-down"
  turn up 20; turn lost 8; shot "glide-5-unknown-without-a-stop"
  turn down 4; shot "glide-6-connecting"; sleep 30; shot "glide-7-down"; turn up 8
}
section() {
  osascript - "sidebar-$1" <<'A'
on run arguments
  tell application "System Events" to tell process "TickrMac"
    repeat with sideButton in buttons of group 1 of splitter group 1 of group 1 of window 1
      try
        if (value of attribute "AXIdentifier" of sideButton) is (item 1 of arguments) then
          click sideButton
          return "SECTION " & (item 1 of arguments)
        end if
      end try
    end repeat
  end tell
  return "NO SECTION " & (item 1 of arguments)
end run
A
  sleep 4
}
# Turns the wheel over the middle of the shown window.
cat > "$RUNNER_TEMP/wheel.swift" <<'S'
import CoreGraphics
import Foundation
let owner = Int32(CommandLine.arguments[1])!, lines = Int32(CommandLine.arguments[2])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
guard let window = windows.first(where: { $0[kCGWindowOwnerPID as String] as? Int32 == owner && $0[kCGWindowLayer as String] as? Int == 0 }),
  let bounds = CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary) else { exit(1) }
let place = CGPoint(x: bounds.minX + bounds.width * 0.6, y: bounds.minY + bounds.height * 0.55)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: place, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(300_000)
for _ in 0..<abs(lines) {
  let turn = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: lines > 0 ? -20 : 20, wheel2: 0, wheel3: 0)
  turn?.location = place
  turn?.post(tap: .cghidEventTap)
  usleep(8_000)
}
S
swiftc -o "$RUNNER_TEMP/wheel" "$RUNNER_TEMP/wheel.swift" || exit 1
# A screen from its top, a page of the wheel at a time, until two pictures are the same.
pages() {
  shot "$1-0"; last="$(md5 -q "$dir/$1-0.png")"
  for page in 1 2 3 4 5; do
    "$RUNNER_TEMP/wheel" "$pid" 22; sleep 2; shot "$1-$page"
    now="$(md5 -q "$dir/$1-$page.png")"; [ "$now" = "$last" ] && { rm "$dir/$1-$page.png"; break; }; last="$now"
  done
}
# Clicks a place of the front window, points from its corner.
cat > "$RUNNER_TEMP/click.swift" <<'S'
import CoreGraphics
import Foundation
let owner = Int32(CommandLine.arguments[1])!, x = Double(CommandLine.arguments[2])!, y = Double(CommandLine.arguments[3])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
guard let window = windows.first(where: { $0[kCGWindowOwnerPID as String] as? Int32 == owner && $0[kCGWindowLayer as String] as? Int == 0 }),
  let bounds = CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary) else { exit(1) }
let place = CGPoint(x: bounds.minX + x, y: bounds.minY + y)
for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
  CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: place, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(150_000)
}
S
swiftc -o "$RUNNER_TEMP/click" "$RUNNER_TEMP/click.swift" || exit 1
# Chooses a page in the list of the Settings window: the rows stand at fixed heights.
press() {
  case "$1" in
    *account) at=61 ;; *status) at=136 ;; *trading) at=174 ;; *environment) at=212 ;; *notifications) at=250 ;;
    *storage) at=288 ;; *advanced) at=327 ;; *app) at=396 ;;
  esac
  "$RUNNER_TEMP/click" "$pid" 110 "$at"; sleep 3
}
walk() {
  [ -z "$LAB_ONLY" ] || { section lab; pages lab; return; }
  [ -n "$SETTINGS_ONLY" ] || for screen in overview chart trades risk lab; do section "$screen"; pages "$screen"; done
  osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 4
  for tab in account status trading environment notifications storage advanced app; do press "settings-tab-$tab"; pages "settings-$tab"; done
}
# Rests the pointer on a place of the front window, points from its corner.
sed '/leftMouseDown/s/, .leftMouseDown, .leftMouseUp//' "$RUNNER_TEMP/click.swift" > "$RUNNER_TEMP/point.swift"
swiftc -o "$RUNNER_TEMP/point" "$RUNNER_TEMP/point.swift" || exit 1
# The day's table: the pointer away from it, then on one row after another.
rows() {
  section trades; "$RUNNER_TEMP/point" "$pid" 600 60; sleep 2; shot trades-away
  for at in 333 362 391 478 507 536 565; do "$RUNNER_TEMP/point" "$pid" 600 "$at"; sleep 2; shot "trades-row-$at"; done
}
# The session strip and the Market card: extended hours traded (hours-all), the regular session only (hours-day).
times() { section risk; pages risk; osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 4
  for tab in status trading; do press "settings-tab-$tab"; pages "settings-$tab"; done; }
# The chart left and opened again while its reads fail, then with the link back.
cut() {
  section chart; sleep 8; shot cut-0-whole
  for _ in 1 2 3; do osascript -e 'tell application "System Events" to keystroke "=" using command down'; sleep 1; done
  sleep 2; shot cut-1-open; section overview; turn nochart 1; section chart; shot cut-2-again
  sleep 14; shot cut-3-after-18; sleep 14; shot cut-4-after-32; turn up 14; shot cut-5-back
  curl -s "$base/$name/__log" > "$dir/reads.json"
}
# The screens that show a position's stop, with the bot answering, silent, and Risk without a link; the menu bar's panel last.
stops() {
  for state in up silent; do
    [ $state = up ] || turn silent 9
    for screen in overview chart trades risk; do section $screen; pages "$state-$screen"; done
  done
  osascript -e 'tell application "System Events" to tell process "TickrMac" to click menu bar item 1 of menu bar 2'; sleep 4
  screencapture -x "$dir/silent-menu.png"
  osascript -e 'tell application "System Events" to key code 53'; turn up 9; turn down 45; section risk; pages down-risk; turn up 1
}
# Overview after a failed read, without a link and with a silent bot; the chart's column and Settings with the silent one.
dots() {
  pages up-overview; section chart; pages up-chart; section overview
  turn nostatus 9; pages nostatus-overview; sleep 25; section chart; section overview; shot nostatus-overview-later; section chart; pages nostatus-chart
  turn up 12; section overview; turn down 5; pages down-overview; sleep 30; section chart; section overview; shot down-overview-later
  turn up 14; turn silent 9; pages silent-overview; section chart; pages silent-chart
  osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 4; press settings-tab-status; pages silent-settings-status
}
# Overview after a failed read and without a link.
match() { turn nostatus 9; pages nostatus-overview; turn up 14; section chart; section overview; turn down 5; pages down-overview; }
# One state of link_server.py a start: the screens that tell it, the narrow chart of a position, the Settings pages.
rest() {
  case "$1" in
    -slow) for n in 0 1 2 3; do shot "slow-$n"; sleep 2; done ;;
    -five) section chart; shot five-chart
      osascript -e 'tell application "System Events" to tell process "TickrMac" to set size of window 1 to {841, 760}'; sleep 4; shot five-chart-841
      turn silent 9; shot five-chart-841-silent; turn up 9
      curl -s -X POST -d '{"symbol":"MVLD"}' "$base/$name/open/commands/flatten" > /dev/null
      for n in 0 1 2 3 4 5 6 7 8; do shot "closing-chart-$n"; sleep 1; done; sleep 8; shot closed-chart ;;
    -one) pages one-overview; curl -s -X POST -d '{"symbol":"MVLD"}' "$base/$name/open/commands/flatten" > /dev/null
      for n in 0 1 2 3 4 5 6 7 8 9 10 11; do shot "closing-overview-$n"; sleep 1; done; sleep 6; shot closed-overview ;;
    -flat) curl -s -X POST -d '{"mode":"leave_open"}' "$base/$name/open/commands/stop-bot" > /dev/null; sleep 18; pages stopped-overview
      osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 4
      for tab in status trading; do press "settings-tab-$tab"; pages "settings-$tab"; done ;;
    -nostoptrade-flat) section trades; pages nostoptrade-trades ;;
    *) pages "${1#-}-overview" ;;
  esac
}
pairs=("en light" "es dark"); [ -z "$REST" ] || pairs=("en light -slow" "es dark -five" "en light -five" "en light -one" "en light -flat" "es dark -flat" "en light -past-flat" "en light -watched" "en light -entry-flat" "en light -nostoptrade-flat"); [ -z "$MATCH" ] || pairs=("en light" "es dark" "en light -late" "es dark -late" "en light -nosettings" "es dark -nosettings"); [ -z "$DOTS" ] || pairs=("en light" "es dark" "en light -late"); [ -z "$ROWS" ] || pairs=("en light" "en dark"); [ -z "$HOURS" ] || pairs=("en light -hours-all" "es dark -hours-all" "en dark -hours-day" "es light -hours-day")
for pair in "${pairs[@]}"; do
  set -- $pair; name="mac-link-$1-$2$3"; dir="$out/$name"; mkdir -p "$dir"
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "($1)" -ApplePersistenceIgnoreState YES -showTour NO -askForNotifications NO \
    -apiBaseURL "$base/$name/open" -appearance "$2" > "$dir/app.log" 2>&1 &
  pid=$!
  if [ "$3" = -slow ]; then sleep 3; rest "$3"; kill $pid; wait $pid 2>/dev/null; continue; fi
  sleep 12; osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true
  if [ -n "$REST" ]; then sleep 4; rest "$3"; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$ROWS" ]; then sleep 4; rows; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$HOURS" ]; then sleep 4; times; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ "$3" = -late ]; then section risk; shot late-risk-0; sleep 25; shot late-risk-1; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ "$3" = -nosettings ]; then section risk; pages nosettings-risk; section overview; shot nosettings-overview; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$MATCH" ]; then sleep 4; match; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$DOTS" ]; then sleep 4; dots; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$STOPS" ]; then sleep 4; stops; [ -z "$CUT" ] || cut; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$CUT" ]; then sleep 4; cut; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$WALK" ]; then sleep 4; walk; kill $pid; wait $pid 2>/dev/null; continue; fi
  if [ -n "$GLIDE_ONLY" ]; then sleep 2; glide; kill $pid; wait $pid 2>/dev/null; continue; fi
  sleep 2; [ -n "$SCREENS_ONLY" ] || states overview
  for screen in risk trades; do section $screen; states $screen; done
  if [ -n "$SCREENS_ONLY" ]; then kill $pid; wait $pid 2>/dev/null; continue; fi
  section overview; shot ring-0-runs
  curl -s -X POST -d '{"state":"on"}' "$base/$name/open/commands/entry-stop" > /dev/null; sleep 8; shot ring-1-paused
  curl -s -X POST -d '{"mode":"leave_open"}' "$base/$name/open/commands/stop-bot" > /dev/null; sleep 18; shot ring-2-stopped; sleep 32; shot ring-3-stopped-old
  kill $pid; wait $pid 2>/dev/null
done
exit 0
