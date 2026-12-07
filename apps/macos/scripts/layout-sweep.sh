#!/bin/sh
# Layout sweep of the macOS app (Tickr/Previews/LayoutSweep.swift): every screen at several
# window sizes, Chart inspector closed and open, in English and Spanish (dark) and English (light),
# on the fixture data, signed in as the UI tests are (a development address needs no sign-in).
# Fails when the app crashes or hangs (for example AppKit's "Update Constraints in Window" loop
# while the window is resized), and when a picture shows a truncated text (a text ending in an
# ellipsis the String Catalogs do not have: apps/scripts/find_truncated_text.swift).
# Needs a logged-in macOS session; no Screen Recording permission.
# Usage: apps/macos/scripts/layout-sweep.sh [output folder, default build/layout-sweep]
#   -> <folder>/<run>/<width>x<height>-<section>[-inspector].png, <run> = en, es (dark), en-light
set -eu
cd "$(dirname "$0")/.."
OUT="${1:-build/layout-sweep}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
# Seconds one run may take before it counts as hung.
LIMIT=420
swift build --product TickrMac
# A bare executable has no bundle that declares Spanish, so macOS would show it in English
# whatever -AppleLanguages says. Wrap the debug build in a minimal app that declares both
# languages, with its own bundle id, so its settings never touch the real app's.
# The String Catalogs are SwiftPM resource bundles, copied into the app's Resources.
APP="build/LayoutSweep.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build --show-bin-path)/TickrMac" "$APP/Contents/MacOS/TickrMac"
mkdir -p "$APP/Contents/Resources"
cp -R "$(swift build --show-bin-path)"/*.bundle "$APP/Contents/Resources/"
# Its id: the app's prefix from its one source (apps/Config/Identity.xcconfig), never the app's own.
PREFIX="$(sed -n 's/^TICKR_BUNDLE_ID_PREFIX = //p' ../Config/Identity.xcconfig)"
[ -n "$PREFIX" ] || { echo "layout-sweep.sh: TICKR_BUNDLE_ID_PREFIX missing in apps/Config/Identity.xcconfig" >&2; exit 1; }
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Tickr</string>
  <key>CFBundleIdentifier</key><string>$PREFIX.mac.layoutsweep</string>
  <key>CFBundleExecutable</key><string>TickrMac</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
BIN="$APP/Contents/MacOS/TickrMac"
status=0
# The address the UI tests use (TickrUITests.developmentAddress): off the bot's own address the
# app shows its screens without a sign-in, and the fixtures answer every read.
ADDRESS="http://127.0.0.1:8766"
for run in en:dark es:dark en:light; do
  lang="${run%%:*}"
  appearance="${run#*:}"
  name="$lang"
  [ "$appearance" = dark ] || name="$lang-$appearance"
  rm -rf "${OUT:?}/$name"
  mkdir -p "$OUT/$name"
  TICKR_FIXTURES=1 TICKR_LAYOUT_SWEEP="$OUT/$name" \
    "$BIN" -AppleLanguages "($lang)" -AppleLocale "${lang}_US" -ApplePersistenceIgnoreState YES \
    -apiBaseURL "$ADDRESS" -appearance "$appearance" > "$OUT/$name.log" 2>&1 &
  pid=$!
  waited=0
  while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt "$LIMIT" ]; do
    sleep 1
    waited=$((waited + 1))
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill -9 "$pid" || true
    echo "::error::layout sweep ($name) hung for ${LIMIT}s"
    status=1
    continue
  fi
  if wait "$pid" && [ -f "$OUT/$name/done" ]; then
    echo "layout sweep ($name): $(ls "$OUT/$name"/*.png | wc -l | tr -d ' ') pictures"
    # Sizes under the window's least size (TickrMacApp.leastWidth) are left out, not faked.
    if [ -f "$OUT/$name/skipped-sizes.txt" ]; then
      echo "layout sweep ($name): left out, smaller than the window's least size:"
      cat "$OUT/$name/skipped-sizes.txt"; echo
    fi
  else
    echo "::error::layout sweep ($name) crashed; last log lines:"
    tail -n 40 "$OUT/$name.log"
    status=1
  fi
done
# No text may be cut: read every picture for an ellipsis.
if ! swift ../scripts/find_truncated_text.swift "$OUT"; then
  echo "::error::layout sweep: truncated text (listed above)"
  status=1
fi
exit "$status"
