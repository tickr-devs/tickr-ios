#!/bin/sh
# Xcode Cloud runs this script after each xcodebuild of an action.
#
# A Swift warning in this repository's own code fails the build, as own-warnings.sh does on GitHub.
# There is no build log here, so the warnings come from the result bundle. Those of the packages lie
# outside the repository's folder.
#
# Each failure has its own exit code: the check on GitHub shows the code, but not the log.
set -u

if [ "$CI_WORKFLOW" = Mac ]; then
  here=$(cd "$(dirname "$0")" && pwd); out=$(mktemp -d)
  echo "$CI_XCODEBUILD_ACTION ended with $CI_XCODEBUILD_EXIT_CODE" > "$out/end.txt"
  xcrun xcresulttool get test-results summary --path "$CI_RESULT_BUNDLE_PATH" > "$out/summary.json" 2>&1
  xcrun xcresulttool get test-results tests --path "$CI_RESULT_BUNDLE_PATH" > "$out/tests.json" 2>&1
  xcrun xcresulttool get build-results --path "$CI_RESULT_BUNDLE_PATH" > "$out/build.json" 2>&1
  xcrun xcresulttool export attachments --path "$CI_RESULT_BUNDLE_PATH" --output-path "$out/attachments" > "$out/export.txt" 2>&1
  bash "$here/send.sh" "$out" "mac-$CI_BUILD_NUMBER-$CI_XCODEBUILD_ACTION"
  exit 0
fi
[ "$CI_XCODEBUILD_ACTION" = build-for-testing ] || exit 0
[ "$CI_XCODEBUILD_EXIT_CODE" = 0 ] || exit 0
[ -d "${CI_RESULT_BUNDLE_PATH:-}" ] || exit 47
results=$(mktemp)
xcrun xcresulttool get build-results --path "$CI_RESULT_BUNDLE_PATH" > "$results" || exit 48
python3 - "$results" "$CI_PRIMARY_REPOSITORY_PATH" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    warnings = json.load(file)["warnings"]
own = [w for w in warnings if sys.argv[2] in w.get("sourceURL", "") and ".swift" in w["sourceURL"]]
print(f"warnings: {len(warnings)}, in our own code: {len(own)}")
for warning in own:
    print(f"error: {warning['message']} ({warning['sourceURL']})")
sys.exit(23 if own else 0)
PY
