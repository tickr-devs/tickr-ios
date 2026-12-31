#!/bin/bash
# The Mac app without an account: the window, every page of the Settings window, the menu bar's panel, and the demo day.
out="$RUNNER_TEMP/out"; mkdir -p "$out"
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

for pair in "en light NO" "en dark NO" "es dark NO" "en light YES"; do
  set -- $pair; name="mac-$1-$2-demo-$3"; dir="$out/$name"; mkdir -p "$dir"
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "($1)" -ApplePersistenceIgnoreState YES -showTour NO -askForNotifications NO \
    -demoDay "$3" -appearance "$2" > "$dir/app.log" 2>&1 &
  pid=$!
  sleep 14; osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true
  sleep 3; shot window
  osascript -e 'tell application "System Events" to tell process "TickrMac" to click menu bar item 1 of menu bar 2'; sleep 4
  screencapture -x "$dir/menu.png"
  osascript -e 'tell application "System Events" to key code 53'; sleep 1
  osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 4
  screencapture -x "$dir/settings-screen.png"
  for tab in account status trading environment notifications storage advanced app; do press "settings-tab-$tab"; pages "settings-$tab"; done
  kill $pid; wait $pid 2>/dev/null
done
exit 0
