#!/bin/sh
# Packages a notarized Reecho app for direct download and prints its SHA-256.
set -eu

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <signed-Reecho.app> <personal-team-id> <new-path.zip>" >&2
    exit 2
fi

case "$1" in
    /*.app) app=$1 ;;
    *.app) app=$PWD/$1 ;;
    *) echo "Expected a path ending in .app." >&2; exit 2 ;;
esac
team=$2
case "$3" in
    /*.zip) output=$3 ;;
    *.zip) output=$PWD/$3 ;;
    *) echo "Expected an output path ending in .zip." >&2; exit 2 ;;
esac
if [ -e "$output" ] || [ -L "$output" ]; then
    echo "Output path already exists: $output" >&2
    exit 2
fi

bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
if [ "$bundle" != app.reecho.mac ]; then
    echo "Expected app.reecho.mac, got $bundle." >&2
    exit 1
fi

/usr/bin/codesign --verify --deep --strict -R='anchor apple generic' "$app"
signature=$(/usr/bin/codesign --display --verbose=4 "$app" 2>&1)
if [ -z "$team" ] || ! printf '%s\n' "$signature" | /usr/bin/grep -Fxq "TeamIdentifier=$team"; then
    echo "The signature does not match the supplied personal team ID." >&2
    exit 1
fi
if ! printf '%s\n' "$signature" | /usr/bin/grep -q '^Authority=Developer ID Application:'; then
    echo "Expected a Developer ID Application signature." >&2
    exit 1
fi
/usr/bin/xcrun stapler validate "$app"
/usr/sbin/spctl --assess --type execute --verbose "$app"

mkdir -p "$(dirname "$output")"
staging=$(mktemp -d "$(dirname "$output")/.reecho-zip.XXXXXX")
trap 'rm -f "$staging/Reecho.zip"; rmdir "$staging"' EXIT
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$staging/Reecho.zip"
/bin/ln -h "$staging/Reecho.zip" "$output"
/usr/bin/shasum -a 256 "$output"
