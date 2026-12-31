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
# Presses a control by its accessibility identifier.
cat > "$RUNNER_TEMP/ax.swift" <<'S'
import AppKit
let app = AXUIElementCreateApplication(Int32(CommandLine.arguments[1])!), id = CommandLine.arguments[2]
func value(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func find(_ e: AXUIElement, _ depth: Int) -> AXUIElement? {
  if value(e, "AXIdentifier") as? String == id { return e }
  guard depth < 60 else { return nil }
  var next = value(e, "AXChildren") as? [AXUIElement] ?? []
  if depth == 0, let bar = value(e, "AXExtrasMenuBar") { next.append(bar as! AXUIElement) }
  for child in next { if let hit = find(child, depth + 1) { return hit } }
  return nil
}
guard AXIsProcessTrusted() else { print("SAY not trusted"); exit(2) }
if id == "menu" {
  // A real click: AXPress does not open a MenuBarExtra's window.
  guard let bar = value(app, "AXExtrasMenuBar"), let item = (value(bar as! AXUIElement, "AXChildren") as? [AXUIElement])?.first,
    let at = value(item, "AXPosition"), let size = value(item, "AXSize") else { print("SAY no menu bar item"); exit(1) }
  var p = CGPoint.zero, s = CGSize.zero
  AXValueGetValue(at as! AXValue, .cgPoint, &p); AXValueGetValue(size as! AXValue, .cgSize, &s)
  print("SAY menu bar item at \(p) \(s)")
  for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: CGPoint(x: p.x + s.width / 2, y: p.y + s.height / 2), mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(150_000)
  }
  exit(0)
}
guard let hit = find(app, 0) else { print("SAY no \(id)"); exit(1) }
print("SAY press \(id): \(AXUIElementPerformAction(hit, "AXPress" as CFString).rawValue)")
S
swiftc -o "$RUNNER_TEMP/ax" "$RUNNER_TEMP/ax.swift" || exit 1
press() { "$RUNNER_TEMP/ax" "$pid" "$1"; sleep 3; }
front() { osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true; sleep 1; }
start() {
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "($1)" -ApplePersistenceIgnoreState YES -showTour "$3" -askForNotifications NO \
    -demoDay NO -appearance "$2" > "$dir/app.log" 2>&1 &
  pid=$!
  sleep 14; front; sleep 2
}
menu() { "$RUNNER_TEMP/ax" "$pid" menu; sleep 3; }

for pair in "en light" "en dark" "es light"; do
  set -- $pair; name="mac-$1-$2"; dir="$out/$name"; mkdir -p "$dir"
  start "$1" "$2" NO
  shot 01-sign-in
  press guest-app-settings; shot 02-look; press settings-tab-account; shot 03-account
  press guest-account-sign-in; sleep 1; screencapture -x "$dir/04-after-sign-in-screen.png"
  menu; screencapture -x "$dir/05-menu.png"
  press guest-panel-sign-in; screencapture -x "$dir/06-after-panel-screen.png"
  press guest-demo-day; sleep 4; shot 07-demo
  menu; screencapture -x "$dir/08-demo-menu.png"; osascript -e 'tell application "System Events" to key code 53'; sleep 1
  front; osascript -e 'tell application "System Events" to keystroke "," using command down'; sleep 3; shot 09-demo-settings
  screencapture -x "$dir/09-demo-settings-screen.png"
  press guest-account-sign-in; sleep 2; screencapture -x "$dir/10-after-demo-sign-in-screen.png"
  press guest-demo-day; sleep 3; press guest-banner-sign-in; sleep 2; shot 11-after-banner
  kill $pid; wait $pid 2>/dev/null
done
dir="$out/mac-tour"; mkdir -p "$dir"; start en light YES
press guest-demo-day; sleep 5; screencapture -x "$dir/1-tour-starts.png"
kill $pid; wait $pid 2>/dev/null
exit 0
