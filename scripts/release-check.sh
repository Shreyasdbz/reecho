#!/usr/bin/env bash
# Check the committed preparation artifacts for a macOS release.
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

check_artifact() {
    local path=$1
    shift
    if ! git cat-file -e "HEAD:$path" 2>/dev/null; then
        printf 'Release artifact is not committed at HEAD: %s\n' "$path" >&2
        failed=1
    elif ! git diff --cached --quiet HEAD -- "$path" || ! git diff --quiet -- "$path"; then
        printf 'Release artifact has uncommitted changes: %s\n' "$path" >&2
        failed=1
    else
        check "$@" "$path"
    fi
}

check_artifact "$notes.md" "Empty GitHub release notes: $notes.md" test -s
check_artifact "$notes.txt" "Empty in-app update notes: $notes.txt" test -s
check_artifact apps/mac/project.yml "MARKETING_VERSION in apps/mac/project.yml must be $version." \
    awk -v expected="\"$version\"" '$1 == "MARKETING_VERSION:" && $2 == expected { found = 1 } END { exit !found }'
check_artifact apps/web-gtm/app/blog/posts.ts "Missing blog post for $version in apps/web-gtm/app/blog/posts.ts." \
    awk -v expected="\"$version\"," '$1 == "release:" && $2 == expected { found = 1 } END { exit !found }'
check_artifact docs/product/feature-set.md "Missing release notes link for $version in docs/product/feature-set.md." \
    grep -Fq "(releases/$version.md)"

if [ "$failed" -ne 0 ]; then
    exit 1
fi
echo "Reecho $version release preparation checks passed."
