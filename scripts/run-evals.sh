#!/bin/sh
# Runs the whole eval suite on this machine and writes the Tier 0 baseline report.
# Fetches the corpus (checksums verified) and, on first use, the Parakeet model; needs
# network for those two things only. Takes a few minutes. See testing/README.md.
#
# Usage: scripts/run-evals.sh [--out report.md] [--skip-app] [--compare run.json]... [--notes FILE]
#   --out       where to write the report (default packages/ReechoEvals/Reports/tier0-baseline.md)
#   --skip-app  do not build and sample the release app (needs Xcode and xcodegen)
#   --compare   a run of another engine on the same corpus (see scripts/compare-whisper-cpp.py)
#   --notes     a text file of observations about this run, one per line, added to the report
# Environment: PASSES (default 4), COLD_RUNS (default 10), IDLE_SECONDS (default 60).
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
out=packages/ReechoEvals/Reports/tier0-baseline.md
skip_app=0
compare=""
invocation="scripts/run-evals.sh"
while [ $# -gt 0 ]; do
    case "$1" in
        --out) out=$2; shift 2 ;;
        --skip-app) skip_app=1; invocation="$invocation --skip-app"; shift ;;
        --compare) compare="$compare --compare $2"; invocation="$invocation --compare $2"; shift 2 ;;
        --notes) compare="$compare --notes-file $2"; invocation="$invocation --notes $2"; shift 2 ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
done

manifest=testing/corpus/manifest.json
audio=testing/corpus/audio
work=testing/corpus/work
mkdir -p "$work"

scripts/fetch-corpus.py
swift build -c release --package-path packages/ReechoParakeet --product reecho-eval
tool=packages/ReechoParakeet/.build/release/reecho-eval

echo "== corpus, ${PASSES:-4} passes"
"$tool" run --manifest "$manifest" --audio "$audio" --out "$work/run.json" --passes "${PASSES:-4}"

echo "== cold: a new process for each of ${COLD_RUNS:-10} clean recordings of 8 to 12 s"
: > "$work/cold.jsonl"
python3 - "$work/run.json" "${COLD_RUNS:-10}" > "$work/cold-ids.txt" <<'PY'
import json, sys
results = json.load(open(sys.argv[1]))["results"]
ten = [r["id"] for r in results if "clean-read" in r["tags"] and 8 <= r["audioSeconds"] <= 12]
print("\n".join(ten[: int(sys.argv[2])]))
PY
while read -r recording; do
    "$tool" cold --manifest "$manifest" --audio "$audio" --recording "$recording" >> "$work/cold.jsonl"
done < "$work/cold-ids.txt"

echo "== idle: ${IDLE_SECONDS:-60} s"
: > "$work/idle.jsonl"
if [ "$skip_app" -eq 0 ]; then
    (cd apps/mac && xcodegen --quiet)
    xcodebuild build -quiet -project apps/mac/Reecho.xcodeproj -scheme Reecho -configuration Release \
        -destination 'platform=macOS' -derivedDataPath "$work/app-build" CODE_SIGNING_ALLOWED=NO
    binary="$work/app-build/Build/Products/Release/Reecho.app/Contents/MacOS/Reecho"
    # Isolate history, dictionary, memo files and preferences from any installed Reecho.
    # Reuse only the already verified public weights. The sampler and cleanup address our PID.
    app_home=$(mktemp -d "${TMPDIR:-/tmp}/reecho-idle.XXXXXX")
    trap 'rm -rf "$app_home"' EXIT
    mkdir -p "$app_home/Library/Application Support/Reecho"
    ln -s "$HOME/Library/Application Support/Reecho/Models" "$app_home/Library/Application Support/Reecho/Models"
    # The launch arguments set the stored setup progress for this launch only: with setup done
    # the app loads the engine at launch, at its first step it has not loaded a model.
    sample_app() {
        CFFIXED_USER_HOME="$app_home" "$binary" -speechProfile balanced -onboarding "$1" > "$work/app.log" 2>&1 &
        app=$!
        "$tool" idle --pid "$app" --process "$2" --engine-loaded "$3" --settle "$4" \
            --seconds "${IDLE_SECONDS:-60}" >> "$work/idle.jsonl" || { kill "$app"; exit 1; }
        kill "$app"
        wait "$app" 2>/dev/null || true
    }
    sample_app done:tryIt "Reecho.app, release build, engine loaded at launch, no dictation yet" true 45
    sample_app open:welcome "Reecho.app, release build, setup at its first step, no model loaded" false 15
fi
"$tool" idle --settle 15 --seconds "${IDLE_SECONDS:-60}" >> "$work/idle.jsonl"

machine="$(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) cores, $(($(sysctl -n hw.memsize) / 1073741824)) GB,"
machine="$machine macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(swift --version 2>/dev/null | head -1)"
# $compare holds zero or more "--compare FILE" and "--notes-file FILE" pairs and must split into words.
# shellcheck disable=SC2086
"$tool" report --manifest "$manifest" --run "$work/run.json" --cold "$work/cold.jsonl" --idle "$work/idle.jsonl" \
    --machine "$machine" --command "$invocation" $compare --out "$out" \
    --note "Reecho source $(git describe --always --dirty --exclude='*'), release build of \`reecho-eval\`, ${PASSES:-4} passes over the corpus; the first pass gives the text." \
    --note "Pipeline as shipped: resample, edge trim, speech engine, rule formatter. Recordings are files; no microphone and no text insertion are involved."
echo "report written to $out"
