#!/bin/bash
# Pictures of the iPhone and iPad taken at Xcode Cloud, for a branch xcode-cloud/frames-<name> that holds
# an order (.github/frames/order.txt). They go to the private repository tickr-frames, as a branch
# <name>-<build number>: Apple's machine keeps no files.
#
# It always ends with an error code, so that Xcode Cloud does not go on to its own build and tests:
# 60 all done, 61 nothing to do here, 62 no key, 63 the build failed, 64 the pictures could not be sent.
#
# The order, one word group per line, parts divided by "|":
#   app|<full commit>                               the app code to build (without it: this branch)
#   serve|link_server.py                            a pretend bot of this folder, beside bot.py
#   shoot|<device>|<test>|<language>|<look>|<name>  as shoot.sh takes them; a test class may follow
set -u
[ "$CI_PRODUCT_PLATFORM" = iOS ] || exit 61
[ -n "${FRAMES_TOKEN:-}" ] || exit 62
# Nothing that is installed, built or tested below sees the key.
key=$FRAMES_TOKEN; unset FRAMES_TOKEN
cd "$(dirname "$0")/../.."
export RUNNER_TEMP=$(mktemp -d)
out=$RUNNER_TEMP/out; mkdir -p "$out"

send() {
  # A film of the simulator has up to 100 MB, more than GitHub takes in one file.
  find "$out" -name film.mp4 -size +15M | while read -r film; do
    avconvert -s "$film" -o "$film.small.mp4" -p PresetHEVC1920x1080 --replace > /dev/null 2>&1 < /dev/null \
      && mv "$film.small.mp4" "$film" || echo "not made smaller: $film" >> "$out/films.log"
  done
  cp "$RUNNER_TEMP"/*.log "$out/" 2>/dev/null
  find "$out" -size +95M -print -delete >> "$out/films.log"
  cd "$out" && git init -q -b pictures && git add -A || exit 64
  git -c user.name=xcode-cloud -c user.email=xcode-cloud@invalid commit -q -m "$CI_BRANCH, app $app" || exit 64
  FRAMES_KEY=$key git -c credential.helper= -c 'credential.helper=!f() { echo username=x; echo "password=$FRAMES_KEY"; }; f' \
    push -q https://github.com/tickr-devs/tickr-frames.git "HEAD:refs/heads/${CI_BRANCH#xcode-cloud/frames-}-$CI_BUILD_NUMBER" || exit 64
  exit "$1"
}

# Xcode Cloud stops a script that prints nothing for 15 minutes; everything below writes to files.
(while sleep 60; do echo "still working"; done) &
talker=$!; trap 'kill $talker' EXIT  # left running, it would hold the script's output open
order=$RUNNER_TEMP/order.txt; cp .github/frames/order.txt "$order" || exit 61
app=$(sed -n 's/^app|//p' "$order"); app=${app:-$CI_COMMIT}
if [ "$app" != "$CI_COMMIT" ]; then
  cp -R .github/frames "$RUNNER_TEMP/frames"; cp apps/ios/Tests/TickrUITests/LayoutSweepUITests.swift "$RUNNER_TEMP/"
  git fetch -q --depth 1 origin "$app" && git checkout -qf FETCH_HEAD || exit 61
  mkdir -p .github/frames; cp "$RUNNER_TEMP/frames/"* .github/frames/
  cp "$RUNNER_TEMP/LayoutSweepUITests.swift" apps/ios/Tests/TickrUITests/
fi

curl -LsSf https://astral.sh/uv/0.11.32/install.sh | sh; export PATH="$HOME/.local/bin:$PATH"
git clone -q --depth 1 https://github.com/tickr-devs/tickr-bot.git bot
(cd bot && uv sync --frozen --python 3.12 && uv run --no-sync tickr demo --build-fixture) > "$RUNNER_TEMP/bot-install.log" 2>&1
python3 .github/frames/bot.py > "$RUNNER_TEMP/bot.log" 2>&1 &
mkdir -p "$RUNNER_TEMP/src"; tar xzf .github/frames/bot-src.tgz -C "$RUNNER_TEMP/src"
bot/.venv/bin/python .github/frames/backtest_server.py "$RUNNER_TEMP/src" > "$RUNNER_TEMP/backtest.log" 2>&1 &
sed -n 's/^serve|//p' "$order" | while read -r server; do
  python3 ".github/frames/$server" > "$RUNNER_TEMP/$server.log" 2>&1 &
done
xcodebuild build-for-testing -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$RUNNER_TEMP/dd" CODE_SIGNING_ALLOWED=NO \
  > "$RUNNER_TEMP/build.log" 2>&1 || send 63
# The list is read on its own channel: xcodebuild would swallow the rest of it.
while IFS='|' read -r -u 3 word device test language look name class; do
  [ "$word" = shoot ] || continue
  TICKR_CLASS=${class:-LayoutSweepUITests} bash .github/frames/shoot.sh "$device" "$test" "$language" "$look" "$name" \
    > "$RUNNER_TEMP/shoot-$name.log" 2>&1 < /dev/null
done 3< "$order"
send 60
