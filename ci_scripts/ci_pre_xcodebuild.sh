#!/bin/sh
# Xcode Cloud runs this script before each xcodebuild of an action.
#
# It runs the tests on another machine than the build, with this folder but without the repository.
# The iOS tests read the bot's fixtures at their path in the repository, so they are put back there.
# ci_scripts/fixtures is a link to them, which Xcode Cloud carries over as files.
#
# Each failure has its own exit code: the check on GitHub shows the code, but not the log.
set -u

[ "$CI_XCODEBUILD_ACTION" = test-without-building ] || exit 0
# The test machine does not set CI_PRIMARY_REPOSITORY_PATH. The tests were compiled with the folder of
# the build machine in them (#filePath), so it has to be this one.
root=/Volumes/workspace/repository
source="$(cd "$(dirname "$0")" && pwd)/fixtures"
ls -la "$(dirname "$source")"
[ -L "$source" ] && [ ! -e "$source" ] && exit 42
[ -d "$source" ] || exit 43
target="$root/tests/api/fixtures"
mkdir -p "$target" || exit 44
if [ ! "$source" -ef "$target" ]; then cp -R "$source/." "$target/" || exit 45; fi
[ -f "$target/status-v1.example.json" ] || exit 46
echo "fixtures: $(ls "$target" | wc -l)"

[ "$CI_WORKFLOW" = Mac ] && bash "$(dirname "$0")/mac-probe.sh"
exit 0
