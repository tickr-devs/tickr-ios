#!/bin/bash
# Builds and tests for their logs only.
[ -n "${FRAMES_TOKEN:-}" ] || exit 62
key=$FRAMES_TOKEN; unset FRAMES_TOKEN
out=$(mktemp -d)
if [ "$CI_PRODUCT_PLATFORM" = iOS ]; then
  apps/ios/scripts/check-project.sh > $out/project.log 2>&1
  xcodebuild build-for-testing -workspace Tickr.xcworkspace -scheme "Tickr iOS Tests" -destination "generic/platform=iOS Simulator" -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO > $out/ios.log 2>&1
else
  swift test --package-path apps/shared > $out/shared.log 2>&1
  swift test --package-path apps/macos > $out/macos.log 2>&1
fi
for f in $out/*.log; do grep -nE "error|warning: |✘|Test run|recorded an issue|TEST|BUILD" $f | sort -u -t: -k2 | head -400 > $f.short; tail -c 400000 $f > $f.t; mv $f.t $f; done
cd $out && git init -q -b logs && git add -A
git -c user.name=xcode-cloud -c user.email=xcode-cloud@invalid commit -q -m "$CI_BRANCH"
FRAMES_KEY=$key git -c credential.helper= -c 'credential.helper=!f() { echo username=x; echo "password=$FRAMES_KEY"; }; f' push -q https://github.com/tickr-devs/tickr-frames.git "HEAD:refs/heads/log-$CI_PRODUCT_PLATFORM-$CI_BUILD_NUMBER" || exit 64
exit 60
