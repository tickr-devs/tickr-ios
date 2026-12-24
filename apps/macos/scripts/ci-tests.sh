#!/bin/sh
# The tests of the shared package and of the macOS app. Used by the macos-app action on GitHub and by
# ci_scripts/ci_post_clone.sh on Xcode Cloud.
set -eu
cd "$(dirname "$0")/../../.."

# The shared package: contract models and design.
swift test --package-path apps/shared
# The truncation check's rules on recognized lines (which ellipses are a catalog text's own), so a
# change to them cannot excuse a cut text unnoticed (ui-tests.yml reads the pictures).
swift apps/scripts/find_truncated_text.swift --self-test
# The macOS app's screen logic. `swift test` builds the app's modules too, so no separate build.
swift test --package-path apps/macos
apps/macos/scripts/check-deployment-target.sh
