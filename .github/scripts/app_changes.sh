#!/bin/bash
# Says whether the change under test touches an app: prints "app=true" or "app=false".
# Usage: app_changes.sh macos|ios. Reads EVENT and the commit range of that event:
# PR_BASE and PR_HEAD (pull_request), BEFORE and AFTER (push), QUEUE_BASE and QUEUE_HEAD
# (merge_group: what this entry adds to the one queued ahead of it, whose own run covers the rest).
# Nightly and manual runs always build.
set -euo pipefail

# The files that change how either app is built or checked.
common='apps/shared/|apps/scripts/select-xcode\.sh$|Tickr\.xcworkspace/|\.github/workflows/apps-queue\.yml$|\.github/scripts/app_changes\.sh$'
case "$1" in
  macos) paths="^($common|apps/macos/|tests/api/fixtures/|src/tickr/api/schema/|apps/scripts/find_truncated_text\.swift$|\.github/(workflows/macos-app\.yml$|actions/macos-app/))" ;;
  ios) paths="^($common|apps/ios/|apps/macos/Tickr/|apps/macos/Package\.(swift|resolved)$|\.github/(workflows/ios-app\.yml$|actions/ios-app/))" ;;
  *) echo "unknown app: $1" >&2; exit 2 ;;
esac

case "$EVENT" in
  pull_request) range="$PR_BASE...$PR_HEAD" ;;
  push) range="$BEFORE..$AFTER" ;;
  merge_group) range="$QUEUE_BASE..$QUEUE_HEAD" ;;
  *) echo "app=true"; exit 0 ;;
esac

# Its own command, so a failing diff stops the job instead of reading as "no changes".
files=$(git diff --name-only --no-renames "$range")
if grep -qE "$paths" <<< "$files"; then echo "app=true"; else echo "app=false"; fi
