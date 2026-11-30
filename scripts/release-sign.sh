#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: $0 VERSION [--dry-run] [--sha COMMIT] [--source-dir DIR] [--notary-profile NAME] [--identity SHA1 | --cloud-team TEAM_ID] [--sparkle-tools DIR]"
}

die() { printf 'release-sign: %s\n' "$*" >&2; exit 1; }

version=
expected_sha=
source_dir=
cloud_team=
dry_run=false
profile=${REECHO_NOTARY_PROFILE:-reecho-notary}
identity=${REECHO_DEVELOPER_IDENTITY:-}
tools=${REECHO_SPARKLE_TOOLS:-"$HOME/.local/share/reecho/Sparkle-2.10.1/bin"}
while (( $# )); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --dry-run) dry_run=true; shift ;;
        --sha|--source-dir|--notary-profile|--identity|--cloud-team|--sparkle-tools)
            (( $# >= 2 )) && [[ -n $2 && $2 != --* ]] || die "$1 needs a value."
            case "$1" in
                --sha) expected_sha=$2 ;;
                --source-dir) source_dir=$2 ;;
                --notary-profile) profile=$2 ;;
                --identity) identity=$2 ;;
                --cloud-team) cloud_team=$2 ;;
                --sparkle-tools) tools=$2 ;;
            esac
            shift 2 ;;
        -*) die "Unknown option: $1" ;;
        *) [[ -z $version ]] || die "Expected exactly one version."
            version=$1; shift ;;
    esac
done
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then usage >&2; exit 2; fi

root=$(cd "${source_dir:-$(dirname "$0")/..}" && pwd -P)
tools=$(cd "$tools" 2>/dev/null && pwd -P) ||
    die "Sparkle 2.10.1 tools not found. Install the official tools or pass --sparkle-tools /path/to/bin."
cd "$root"
[[ $(uname -s) == Darwin ]] || die "Run on the signing Mac."
xcodebuild -version >/dev/null 2>&1 ||
    die "Install full Xcode, select it with xcode-select, and complete its first-launch setup."
if ! xcrun --find notarytool >/dev/null 2>&1 || ! xcrun --find stapler >/dev/null 2>&1; then
    die "The selected Xcode must provide notarytool and stapler."
fi
command -v xcodegen >/dev/null || die "Install XcodeGen with brew install xcodegen."

[[ -z $(git status --porcelain --untracked-files=all) ]] ||
    die "Working tree is not clean. Commit or move local changes before signing."
head=$(git rev-parse --verify HEAD)
if [[ -n $expected_sha ]]; then
    [[ $expected_sha =~ ^[0-9a-fA-F]{40}$ && $head == "$expected_sha" ]] ||
        die "Check out the full tested SHA passed to --sha before signing."
else
    remote_main=$(git ls-remote --exit-code origin refs/heads/main) ||
        die "Could not verify origin/main. Check the remote and network access."
    [[ $head == "${remote_main%%$'\t'*}" ]] ||
        die "HEAD is not current origin/main. Check out the tested main commit or pass --sha with its full SHA."
fi
tag=v$version
if git show-ref --verify --quiet "refs/tags/$tag"; then die "Local tag $tag already exists."; fi
remote_tag_status=0
git ls-remote --exit-code origin "refs/tags/$tag" >/dev/null || remote_tag_status=$?
case "$remote_tag_status" in
    0) die "Tag $tag already exists on origin. Do not move published tags." ;;
    2) ;;
    *) die "Could not check tag $tag on origin. Check network access and retry." ;;
esac

notes="$root/docs/product/releases/$version.txt"
dist="$root/dist/$version"
[[ -s $notes ]] || die "Missing in-app notes: docs/product/releases/$version.txt."
[[ ! -e $dist && ! -L $dist ]] || die "$dist already exists; move it out of the way before retrying."
"$root/scripts/release-check.sh" "$version" || die "Fix the release preparation errors above before signing."

project=apps/mac/project.yml
published=apps/web-gtm/public/appcast.xml
build=$(awk '$1 == "CURRENT_PROJECT_VERSION:" {gsub(/"/, "", $2); print $2}' "$project")
[[ $build =~ ^[1-9][0-9]*$ ]] || die "Set a positive integer CURRENT_PROJECT_VERSION in $project."
[[ $(/usr/bin/xmllint --xpath "count(/rss/channel/item/*[local-name()='version'])" "$published") -gt 0 ]] ||
    die "Could not read the published build number from $published."
[[ $(/usr/bin/xmllint --xpath "count(/rss/channel/item/*[local-name()='version'][not(number(.) < $build)])" "$published") == 0 ]] ||
    die "Increase CURRENT_PROJECT_VERSION beyond all builds in $published."

sparkle_version=2.10.1
account=app.reecho.mac.updates
pinned=$(awk '$1 == "Sparkle:" {sparkle=1; next} sparkle && $1 == "exactVersion:" {gsub(/"/, "", $2); print $2; exit}' "$project")
[[ $pinned == "$sparkle_version" ]] ||
    die "Sparkle pin changed. Update this script's official tool hashes and the release guide."
verify_tool() {
    local tool=$1 expected=$2 actual
    [[ -x $tools/$tool ]] || die "Missing $tools/$tool. Install the official Sparkle $sparkle_version distribution."
    actual=$(/usr/bin/shasum -a 256 < "$tools/$tool")
    [[ ${actual%% *} == "$expected" ]] ||
        die "$tool does not match the official Sparkle $sparkle_version distribution. Replace the tools in $tools."
}
verify_tool generate_appcast cdc53c1da293c5f89648929678df2072f72a9f18d91744a06fcb8cc0e12a3219
verify_tool sign_update 43c249771bafc3aa581228abae00731a012d324691b8292860896635050be76b
verify_tool generate_keys c37679f98d9121981cf7b2d18592fdc8b44931bffa604acf10c9e11791b6222e

if [[ -n $cloud_team ]]; then
    [[ -z $identity ]] || die "Choose either --cloud-team or a local signing identity."
    [[ $cloud_team =~ ^[A-Z0-9]{10}$ ]] || die "Pass the existing 10-character Apple team ID to --cloud-team."
    team=$cloud_team
    archive_signing=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
else
    identities=$(security find-identity -v -p codesigning) ||
        die "Could not inspect signing identities. Unlock your keychain and retry."
    matches=$(awk -v wanted="$identity" '/"Developer ID Application:/ && (wanted == "" || toupper($2) == toupper(wanted))' <<< "$identities")
    [[ -n $matches ]] ||
        die "No matching local Developer ID Application identity. Import it or use --cloud-team with the existing team."
    [[ $matches != *$'\n'* ]] ||
        die "Multiple Developer ID Application identities found. Use --identity with a SHA-1 from security find-identity -v -p codesigning."
    identity=$(awk '{print $2}' <<< "$matches")
    [[ $matches =~ \(([A-Z0-9]{10})\)\"$ ]] ||
        die "Could not determine the Developer ID team from the identity name."
    team=${BASH_REMATCH[1]}
    archive_signing=("DEVELOPMENT_TEAM=$team" CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$identity")
    xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
        die "Notary profile '$profile' did not authenticate. Check network access and run xcrun notarytool store-credentials '$profile'."
fi
public_key=$("$tools/generate_keys" --account "$account" -p 2>/dev/null) ||
    die "No usable Sparkle key for $account. Restore the existing release key; do not generate a replacement."
expected_key=$(awk '$1 == "SUPublicEDKey:" {print $2}' "$project")
[[ -n $expected_key && $public_key == "$expected_key" ]] ||
    die "The Sparkle key in Keychain does not match SUPublicEDKey. Restore the existing release key."

echo "Preflights passed for Reecho $version (build $build), commit $head, team $team."
if "$dry_run"; then
    if [[ -n $cloud_team ]]; then echo "Xcode checks cloud signing access at export."; fi
    echo "Dry run: no archive, notarization, output, or tag created."
    exit 0
fi

mkdir -p "$root/dist"
work=$(mktemp -d "$root/dist/.release-$version.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/output"
mkdir "$stage" "$work/source"
git archive --format=tar "$head" | tar -xf - -C "$work/source"
(
    cd "$work/source/apps/mac"
    xcodegen --quiet
    xcodebuild archive -project Reecho.xcodeproj -scheme Reecho -configuration Release \
        -destination 'generic/platform=macOS' -archivePath "$work/Reecho.xcarchive" \
        "${archive_signing[@]}"
)
options="$work/ExportOptions.plist"
/usr/bin/plutil -create xml1 "$options"
/usr/bin/plutil -insert method -string developer-id "$options"
/usr/bin/plutil -insert teamID -string "$team" "$options"
export_args=(-exportArchive -archivePath "$work/Reecho.xcarchive" -exportOptionsPlist "$options")
if [[ -n $cloud_team ]]; then
    /usr/bin/plutil -insert signingStyle -string automatic "$options"
    /usr/bin/plutil -insert manageAppVersionAndBuildNumber -bool false "$options"
    /usr/bin/plutil -insert destination -string upload "$options"
    xcodebuild "${export_args[@]}" -exportPath "$work/upload" -allowProvisioningUpdates
    /usr/bin/plutil -replace destination -string export "$options"
    xcodebuild "${export_args[@]}" -exportPath "$work/export" -allowProvisioningUpdates
else
    /usr/bin/plutil -insert signingStyle -string manual "$options"
    /usr/bin/plutil -insert signingCertificate -string "$identity" "$options"
    xcodebuild "${export_args[@]}" -exportPath "$work/export"
fi

app="$work/export/Reecho.app"
plist="$app/Contents/Info.plist"
[[ $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$plist") == "$version" &&
    $(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$plist") == "$build" &&
    $(/usr/libexec/PlistBuddy -c 'Print SUPublicEDKey' "$plist") == "$public_key" ]] ||
    die "The exported app does not match the prepared version, build, or Sparkle key."
if [[ -z $cloud_team ]]; then
    /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$work/notarization.zip"
    xcrun notarytool submit "$work/notarization.zip" --keychain-profile "$profile" --wait ||
        die "Notarization failed. Use the submission ID above with xcrun notarytool log."
fi
xcrun stapler staple "$app"
xcrun stapler validate "$app"
/usr/sbin/spctl -a -vvv --type execute "$app"

base="Reecho-$version-macOS"
"$work/source/infra/macos/package.sh" "$app" "$team" "$stage/$base.zip"
(
    cd "$stage"
    /usr/bin/shasum -a 256 "$base.zip" > "$base.zip.sha256"
)
cp "$work/source/docs/product/releases/$version.txt" "$stage/$base.txt"
prefix=https://reechovoice.com/downloads/
feed="$stage/appcast.xml"
previous_feed="$work/source/$published"
cp "$previous_feed" "$feed"
"$tools/sign_update" --account "$account" --verify "$feed"
"$tools/generate_appcast" --account "$account" --maximum-versions 0 --maximum-deltas 0 \
    --embed-release-notes --download-url-prefix "$prefix" --link https://reechovoice.com/ "$stage"
[[ $(/usr/bin/xmllint --xpath 'count(/rss/channel)' "$feed") == 1 ]] ||
    die "Sparkle did not generate a valid appcast with one channel."
bundle_node="/rss/channel/*[local-name()='bundleIdentifier']"
[[ $(/usr/bin/xmllint --xpath "count($bundle_node)" "$feed") == 1 &&
    $(/usr/bin/xmllint --xpath "string($bundle_node)" "$feed") == app.reecho.mac ]] ||
    die "The appcast did not preserve the Reecho bundle identifier."
older_items="/rss/channel/item[*[local-name()='version'][number(.) < $build]]"
old_entries=$(/usr/bin/xmllint --noblanks --xpath "$older_items" "$previous_feed")
preserved_entries=$(/usr/bin/xmllint --noblanks --xpath "$older_items" "$feed")
[[ $preserved_entries == "$old_entries" ]] ||
    die "The appcast did not preserve the previous signed update entries."
"$tools/sign_update" --account "$account" "$feed"
"$tools/sign_update" --account "$account" --verify "$feed"
enclosure="/rss/channel/item[*[local-name()='version']='$build']/enclosure[@url='$prefix$base.zip']"
signature=$(/usr/bin/xmllint --xpath "string($enclosure/@*[local-name()='edSignature'])" "$feed")
[[ -n $signature ]] || die "No signed enclosure found for $prefix$base.zip."
"$tools/sign_update" --account "$account" --verify "$stage/$base.zip" "$signature"

[[ ! -e $dist && ! -L $dist ]] || die "$dist appeared during signing; refusing to overwrite it."
mv "$stage" "$dist"
echo "Signed release: $dist"
echo "Source: $head (tag $tag only after validation). Nothing was published."
