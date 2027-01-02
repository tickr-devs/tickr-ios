#!/bin/bash
# The Mac app's sign-in against recover_stub.py (its address is set by the workflow): the card,
# the code step, a wrong code, and "Finish setting up"; light, dark and Spanish.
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
keys() { osascript -e "tell application \"System Events\" to keystroke \"$1\"" || echo "keystroke refused"; sleep 1; }
key() { osascript -e "tell application \"System Events\" to key code $1" || echo "key code refused"; sleep 1; }
# The runner's own "Allow Python to find devices on local networks?" prompt (from the stub) covers the
# window; answer it wherever it sits so the frames show only the app.
allow() {
  osascript -e 'tell application "System Events"
    repeat with p in (every process)
      try
        repeat with w in (every window of p)
          if exists button "Allow" of w then click button "Allow" of w
        end repeat
      end try
    end repeat
  end tell' > /dev/null 2>&1 || true
}
front() { osascript -e 'tell application "System Events" to set frontmost of (first process whose name is "TickrMac") to true' || true; }
shot() { allow; front; sleep 1; screencapture -x "$out/$name/$1.png"; }
# One run: start the app, the card, then email and password (tab between, return sends).
run() {
  name="mac-signin-$1-$2-$3"; mkdir -p "$out/$name"
  "$app/Contents/MacOS/TickrMac" -AppleLanguages "($2)" -ApplePersistenceIgnoreState YES -showTour NO \
    -appearance "$1" > "$out/$name/app.log" 2>&1 &
  pid=$!
  sleep 5; front
  sleep 2; shot 1-card
  keys "$3@example.invalid"; key 48; keys "made-up"; shot 2-typed
  key 36; sleep 4; shot 3-next
  if [ "$3" = anna ]; then keys "123456"; sleep 4; shot 4-wrong-code; fi
  kill $pid; wait $pid 2>/dev/null
}
run light en anna
run dark en anna
run light en setup
run dark es setup
run dark es anna
exit 0
