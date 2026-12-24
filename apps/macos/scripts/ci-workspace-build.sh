#!/bin/bash
# Builds the macOS app and its UI test runner through the root workspace, as Xcode does, without
# running them. Used by the macos-app action on GitHub and by ci_scripts/ci_post_clone.sh on Xcode
# Cloud. Usage: ci-workspace-build.sh DERIVED_DATA_FOLDER
set -euo pipefail
derived=$1
cd "$(dirname "$0")/../../.."

log=$(mktemp)
trap 'rm -f "$log"' EXIT
xcodebuild -version
# The build's own exit status, not tee's, decides (pipefail).
xcodebuild -workspace Tickr.xcworkspace -scheme "Tickr macOS" \
  -destination "platform=macOS" -derivedDataPath "$derived" \
  CODE_SIGN_IDENTITY=- build-for-testing 2>&1 | tee "$log"
# Our own Swift warnings fail the job: the owner's Xcode stops on them (own-warnings.sh).
apps/scripts/own-warnings.sh "$log"
