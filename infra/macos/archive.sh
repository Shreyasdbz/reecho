#!/bin/sh
# Builds and inspects an unsigned macOS release archive for local preflight.
set -eu

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <new-path.xcarchive>" >&2
    exit 2
fi

case "$1" in
    /*.xcarchive) archive=$1 ;;
    *.xcarchive) archive=$PWD/$1 ;;
    *) echo "Expected a path ending in .xcarchive." >&2; exit 2 ;;
esac

if [ -e "$archive" ] || [ -L "$archive" ]; then
    echo "Archive path already exists: $archive" >&2
    exit 2
fi

root=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$(dirname "$archive")"
cd "$root/apps/mac"
xcodegen --quiet
xcodebuild archive -project Reecho.xcodeproj -scheme Reecho -configuration Release \
    -destination 'generic/platform=macOS' -archivePath "$archive" CODE_SIGNING_ALLOWED=NO

app="$archive/Products/Applications/Reecho.app"
info="$app/Contents/Info.plist"
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$info")
/usr/bin/plutil -lint "$app/Contents/Resources/PrivacyInfo.xcprivacy"
echo "Bundle ID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info")"
echo "Version: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")"
echo "Build: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$info")"
echo "Minimum macOS: $(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$info")"
echo "Architectures: $(/usr/bin/lipo -archs "$app/Contents/MacOS/$executable")"
echo "Unsigned archive: $archive"
