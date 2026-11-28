#!/usr/bin/env bash
# Runs the same checks as .github/workflows/ci.yml on this machine.
# The app build step runs only on macOS; the package steps also run on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive packages apps
scripts/check-coverage.sh packages/ReechoCore 90
scripts/check-coverage.sh packages/ReechoEvals 90
scripts/fetch-corpus.py --check

if [[ "$(uname)" == "Darwin" ]]; then
    swift test --package-path packages/ReechoParakeet
    (cd apps/mac && xcodegen)
    xcodebuild build -project apps/mac/Reecho.xcodeproj -scheme Reecho \
        -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
else
    echo "Skipped on $(uname): ReechoParakeet tests and the app build need macOS."
fi
