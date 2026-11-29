#!/usr/bin/env bash
# Check the tracked preparation artifacts for a macOS release.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$#" -ne 1 ] || [[ ! $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: $0 <version> (for example, 0.5.0)" >&2
    exit 2
fi

version=$1
notes="docs/product/releases/$version"
failed=0

check() {
    local message=$1
    shift
    if ! "$@"; then
        printf '%s\n' "$message" >&2
        failed=1
    fi
}

check "Missing GitHub release notes: $notes.md" test -s "$notes.md"
check "Missing in-app update notes: $notes.txt" test -s "$notes.txt"
check "MARKETING_VERSION in apps/mac/project.yml must be $version." \
    awk -v expected="\"$version\"" '$1 == "MARKETING_VERSION:" && $2 == expected { found = 1 } END { exit !found }' \
    apps/mac/project.yml
check "Missing blog post for $version in apps/web-gtm/app/blog/posts.ts." \
    awk -v expected="\"$version\"," '$1 == "release:" && $2 == expected { found = 1 } END { exit !found }' \
    apps/web-gtm/app/blog/posts.ts
check "Missing release notes link for $version in docs/product/feature-set.md." \
    grep -Fq "(releases/$version.md)" docs/product/feature-set.md

if [ "$failed" -ne 0 ]; then
    exit 1
fi
echo "Reecho $version release preparation checks passed."
