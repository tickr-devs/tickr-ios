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
for pair in "en light" "es dark"; do
  set -- $pair; name="mac-link-$1-$2"; dir="$out/$name"; mkdir -p "$dir"
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "($1)" -ApplePersistenceIgnoreState YES -showTour NO -askForNotifications NO \
    -apiBaseURL "$base/$name/open" -appearance "$2" > "$dir/app.log" 2>&1 &
  pid=$!
  sleep 12; osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true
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
