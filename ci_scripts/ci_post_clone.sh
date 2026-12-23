#!/bin/sh
# Xcode Cloud runs this script after it has cloned the repository, before it resolves the packages.
# The name and the folder (next to Tickr.xcworkspace) are fixed by Xcode Cloud.
#
# Xcode Cloud builds only with committed package versions, and looks for those of a workspace in the
# workspace. Tickr.xcworkspace has none of its own (.gitignore): it gets the ones the iOS project
# commits, so the versions stay written in one place.
set -eu

cd "$(dirname "$0")/.."
pins=xcshareddata/swiftpm/Package.resolved
mkdir -p "$(dirname "Tickr.xcworkspace/$pins")"
cp "apps/ios/Tickr.xcodeproj/project.xcworkspace/$pins" "Tickr.xcworkspace/$pins"
xcodebuild -version
