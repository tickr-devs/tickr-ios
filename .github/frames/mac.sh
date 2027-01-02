#!/bin/bash
# The Mac app's own window while the day's flow is held back, one picture a second, light and dark.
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
for look in light dark; do
  name="mac-strip-$look"; mkdir -p "$out/$name"
  curl -s "http://127.0.0.1:8811/$name/__ctl?flow_delay=9" > /dev/null
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "(en)" -ApplePersistenceIgnoreState YES -showTour NO \
    -apiBaseURL "http://127.0.0.1:8811/$name/open" -appearance "$look" > "$out/$name/app.log" 2>&1 &
  pid=$!
  sleep 2; osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true
  for n in $(seq -w 1 20); do screencapture -x "$out/$name/$n.png"; sleep 0.8; done
  kill $pid; wait $pid 2>/dev/null
done
exit 0
