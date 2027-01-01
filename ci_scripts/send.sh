#!/bin/bash
# send.sh <folder> <branch>: the folder's files as a branch of the private repository tickr-frames.
cd "$1" || exit 1
find . -size +95M -print -delete
git init -q -b pictures && git add -A
git -c user.name=xcode-cloud -c user.email=xcode-cloud@invalid commit -q -m "$CI_BRANCH"
git -c credential.helper= -c 'credential.helper=!f() { echo username=x; echo "password=$FRAMES_TOKEN"; }; f' \
  push -q https://github.com/tickr-devs/tickr-frames.git "HEAD:refs/heads/$2"
