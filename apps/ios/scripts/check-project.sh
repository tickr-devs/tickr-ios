#!/bin/sh
# Fails unless the committed Tickr.xcodeproj is exactly what project.yml generates. Used by the
# ios-app action on GitHub and by ci_scripts/ci_post_clone.sh on Xcode Cloud.
set -eu
cd "$(dirname "$0")/.."

# Pinned: a new XcodeGen release could change the output and fail the check below.
version=2.46.0
# The release asset's SHA-256: a replaced download fails here instead of running.
sha256=4d9e34b62172d645eed6457cac13fc222569974098ef4ee9c3368bedf0196806

tool=$(mktemp -d)
trap 'rm -rf "$tool"' EXIT
curl -fsSL -o "$tool/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
echo "$sha256  $tool/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$tool/xcodegen.zip" -d "$tool"
"$tool/xcodegen/bin/xcodegen" generate

# git status also catches files the generator deleted or added (a staged diff would hide deletions).
changes=$(git status --porcelain --untracked-files=all -- .)
if [ -n "$changes" ]; then
  echo "$changes"
  git diff -- .
  echo "::error::Tickr.xcodeproj differs from project.yml: run xcodegen in apps/ios and commit"
  exit 1
fi
test -f "Tickr.xcodeproj/xcshareddata/xcschemes/Tickr iOS.xcscheme"
