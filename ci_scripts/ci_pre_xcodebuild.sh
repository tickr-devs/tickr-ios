#!/bin/sh
# Xcode Cloud runs this script before each xcodebuild of an action.
#
# It runs the tests on another machine than the build, with this folder but without the repository.
# The iOS tests read the bot's fixtures at their path in the repository, so they are put back there.
# ci_scripts/fixtures is a link to them, which Xcode Cloud carries over as files.
set -eu

[ "$CI_XCODEBUILD_ACTION" = test-without-building ] || exit 0
target="$CI_PRIMARY_REPOSITORY_PATH/tests/api/fixtures"
mkdir -p "$target"
cp -R "$(dirname "$0")/fixtures/." "$target/"
test -f "$target/status-v1.example.json"
echo "fixtures: $(ls "$target" | wc -l)"
