#!/usr/bin/env bash
# Runs a package's tests with coverage and fails when line coverage of its
# own sources is below the floor.
# Usage: scripts/check-coverage.sh <package-dir> <minimum-percent>
set -euo pipefail

package_dir=$1
minimum=$2

cd "$package_dir"
swift test --enable-code-coverage
report=$(swift test --show-codecov-path)

python3 - "$report" "$minimum" "$PWD/Sources/" <<'PY'
import json, sys

report, minimum, sources = sys.argv[1], float(sys.argv[2]), sys.argv[3]
files = [f for f in json.load(open(report))["data"][0]["files"] if f["filename"].startswith(sources)]
covered = sum(f["summary"]["lines"]["covered"] for f in files)
total = sum(f["summary"]["lines"]["count"] for f in files)
percent = 100 * covered / total if total else 0
print(f"line coverage: {percent:.1f}% ({covered}/{total}), floor {minimum:.0f}%")
sys.exit(0 if percent >= minimum else 1)
PY
