#!/bin/sh
# Xcode Cloud runs this script after each xcodebuild of an action.
#
# A Swift warning in this repository's own code fails the build, as own-warnings.sh does on GitHub.
# There is no build log here, so the warnings come from the result bundle. Those of the packages lie
# outside the repository's folder.
#
# Each failure has its own exit code: the check on GitHub shows the code, but not the log.
set -u

# The workflow "Mac" sends what its UI tests attached, under the names the tests gave.
if [ "$CI_WORKFLOW" = Mac ]; then
  [ "$CI_XCODEBUILD_ACTION" = test-without-building ] || exit 0
  here=$(cd "$(dirname "$0")" && pwd)
  out=$(mktemp -d)
  xcrun xcresulttool get test-results summary --path "$CI_RESULT_BUNDLE_PATH" > "$out/summary.json"
  xcrun xcresulttool export attachments --path "$CI_RESULT_BUNDLE_PATH" --output-path "$out/raw" > /dev/null
  python3 - "$out" <<'PY'
import json
import pathlib
import re
import sys

out = pathlib.Path(sys.argv[1])
for test in json.loads((out / "raw/manifest.json").read_text()):
    folder = out / re.sub(r"[^\w-]+", "_", test["testIdentifier"]).strip("_")
    for item in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.|$)", "", item["suggestedHumanReadableName"])
        target = folder / re.sub(r"[^\w.-]+", "_", name)
        if target.suffix not in (".png", ".jpeg", ".mp4", ".txt"):
            continue
        folder.mkdir(exist_ok=True)
        while target.exists():
            target = target.with_stem(target.stem + "-")
        (out / "raw" / item["exportedFileName"]).rename(target)
PY
  rm -r "$out/raw"
  bash "$here/send.sh" "$out" "mac-${CI_BRANCH#xcode-mac/}-$CI_BUILD_NUMBER" || exit 64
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
