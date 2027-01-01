#!/bin/sh
# Xcode Cloud runs this script after it has cloned the repository, before it resolves the packages.
# The name and the folder (next to Tickr.xcworkspace) are fixed by Xcode Cloud.
#
# Xcode Cloud builds only with committed package versions, and looks for those of a workspace in the
# workspace. Tickr.xcworkspace has none of its own (.gitignore): it gets the ones the iOS project
# commits, so the versions stay written in one place.
set -eu

# An order of pictures is another job altogether.
case "${CI_BRANCH:-}" in
  xcode-cloud/frames-*) exec bash "$(dirname "$0")/../.github/frames/cloud.sh" ;;
esac

cd "$(dirname "$0")/.."
pins=xcshareddata/swiftpm/Package.resolved
mkdir -p "$(dirname "Tickr.xcworkspace/$pins")"
cp "apps/ios/Tickr.xcodeproj/project.xcworkspace/$pins" "Tickr.xcworkspace/$pins"

# The workflow's settings at Apple choose the Xcode; a build with another one than GitHub's is no
# replacement for it, so it stops here. Exit codes 40 to 49 in this folder mean that Xcode Cloud is not
# set up as the scripts need; the merge queue then waits for GitHub (.github/scripts/first_mac.py).
want=$(sed -n 's/^XCODE_VERSION=//p' apps/scripts/select-xcode.sh)
have=$(xcodebuild -version | sed -n 's/^Xcode //p')
if [ -z "$want" ] || [ "$have" != "$want" ]; then
  echo "error: Xcode Cloud builds with Xcode $have, apps/scripts/select-xcode.sh asks for $want"
  exit 40
fi
echo "Xcode $have"

# The checks around the action itself, the same scripts GitHub runs. A failure fails the build.
# The workflow "Mac" only runs UI tests, the ones .github/frames/mac-tests.txt names.
if [ "$CI_WORKFLOW" = Mac ]; then
  python3 .github/frames/mac-select.py
  exit 0
fi

case "$CI_PRODUCT_PLATFORM" in
  iOS)
    apps/ios/scripts/check-project.sh
    ;;
  macOS)
    apps/macos/scripts/ci-tests.sh
    apps/macos/scripts/ci-workspace-build.sh "$CI_DERIVED_DATA_PATH"
    ;;
  *)
    echo "error: no checks are written for the platform $CI_PRODUCT_PLATFORM"
    exit 41
    ;;
esac
